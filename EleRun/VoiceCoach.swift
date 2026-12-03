import AVFoundation
import UIKit

// NotificationCenter removal is thread-safe; this owner also cleans up when
// the main-actor coach is released from a nonisolated deinitializer.
private final class AudioObserverTokens {
    private var values: [NSObjectProtocol] = []
    func append(_ token: NSObjectProtocol) { values.append(token) }
    deinit {
        for token in values { NotificationCenter.default.removeObserver(token) }
    }
}

@MainActor
final class VoiceCoach: NSObject, AVAudioPlayerDelegate {
    private var player: AVAudioPlayer?
    private let alerts = WorkoutAlerts()
    private let notifications = AudioObserverTokens()
    private var cueTask: Task<Void, Never>?
    private var playbackID: UUID?
    private var audioActive = false
    private var returning = false
    private var plannedJog = false
    private var interrupted = false
    private var routeBlocked = false
    private var hasJogged = false
    private var backgroundTask = UIBackgroundTaskIdentifier.invalid
    private var recentRecordings = UserDefaults.standard.stringArray(forKey: "coach.recentRecordings") ?? []
    private var recentEncouragements = UserDefaults.standard.stringArray(forKey: "coach.recordedEncouragements") ?? []
    private var options = WorkoutOptions()
    var onInterruption: (() -> Void)?
    var onRouteLoss: (() -> Void)?
    var onFailure: (() -> Void)?

    override init() {
        super.init()
        let center = NotificationCenter.default
        notifications.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let began = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt) == AVAudioSession.InterruptionType.began.rawValue
            Task { @MainActor in
                self?.interrupted = began
                if began { self?.stop(); self?.onInterruption?() }
                // Do not replay an obsolete interval after a phone call. Resume explicitly.
            }
        })
        notifications.append(center.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] note in
            let lost = (note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt) == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue
            if lost { Task { @MainActor in
                self?.routeBlocked = true
                self?.stop()
                self?.onRouteLoss?()
            } }
        })
        notifications.append(center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.stop()
                self?.onInterruption?()
            }
        })
    }

    func begin(_ options: WorkoutOptions, plan: TrainingPlan? = nil) {
        stop()
        self.options = options
        returning = plan?.adjustment == .returning
        plannedJog = (plan?.jogSeconds ?? 0) > 0
        interrupted = false
        routeBlocked = false
        hasJogged = false
    }

    func pause(automatic: Bool) {
        play(automatic ? .autoPaused : .paused, priority: true)
    }

    func resume(automatic: Bool) {
        play(automatic ? .autoResumed : .resumed, priority: true)
    }

    func transition(_ phase: WorkoutPhase) {
        let cue: CoachCue
        switch phase.title {
        case "Warm up":
            if returning { cue = .comeback }
            else if options.mode == .indoor && plannedJog {
                cue = [.warmup, .indoorStart].randomElement() ?? .warmup
            } else { cue = .warmup }
        case "Easy jog":
            cue = hasJogged ? .jogAgain : .jog
            hasJogged = true
        case "Cool down": cue = .cooldown
        default: cue = hasJogged ? ([CoachCue.walk, .walkEarned].randomElement() ?? .walk) : .startEasy
        }
        play(cue, vibrate: true, priority: true)
    }

    func finish() { play(.done, vibrate: true, priority: true) }
    func upcomingChange() { play(.almost) }
    func preview() { play(.sample, vibrate: true, priority: true) }

    @discardableResult
    func progress(_ cue: CoachCue) -> Bool {
        guard options.encouragement, cueTask == nil, player == nil, !interrupted, !routeBlocked,
              options.voice else { return false }
        play(cue)
        return true
    }

    func encourage(phase: String, uphill: Bool = false) {
        guard cueTask == nil, player == nil, options.voice, options.encouragement else { return }
        let choices = CoachPhrases.encouragement(phase: phase, mode: options.mode, uphill: uphill)
        let available = choices.filter { !recentEncouragements.contains($0.rawValue) }
        let pool = available.isEmpty ? choices.filter { $0.rawValue != recentEncouragements.last } : available
        guard let cue = pool.randomElement() else { return }
        recentEncouragements.append(cue.rawValue)
        recentEncouragements = Array(recentEncouragements.suffix(choices.count - 1))
        UserDefaults.standard.set(recentEncouragements, forKey: "coach.recordedEncouragements")
        play(cue)
    }

    private func play(_ cue: CoachCue, vibrate: Bool = false, priority: Bool = false) {
        guard !interrupted, !routeBlocked else { return }
        guard options.voice else {
            if vibrate { alerts.vibrate() }
            return
        }
        if cueTask != nil || player != nil {
            guard priority else { return }
            cancelPlayback()
        }
        let id = UUID()
        playbackID = id
        cueTask = Task { [weak self] in
            guard let self else { return }
            do {
                try Task.checkCancellation()
                guard let url = recording(for: cue) else { throw PlaybackError.missingRecording }
                // File decoding and the small voice lift never run on the UI/audio callback queue.
                let data = try await Task.detached(priority: .userInitiated) {
                    try CoachAudio.enhancedRecording(at: url)
                }.value
                try Task.checkCancellation()
                guard playbackID == id else { return }
                let next = try AVAudioPlayer(data: data)
                next.volume = Float(min(1, max(0.2, options.voiceVolume)))
                next.delegate = self
                let audio = AVAudioSession.sharedInstance()
                // Explicit mixing keeps Spotify/Apple Music playing; iOS lowers it only for this cue.
                try audio.setCategory(.playback, mode: .voicePrompt, options: [.mixWithOthers, .duckOthers])
                try audio.setActive(true)
                audioActive = true
                beginCueBackgroundTask()
                guard next.prepareToPlay() else { throw PlaybackError.unableToPlay }
                player = next
                let toneDuration = try alerts.play()
                if vibrate { alerts.vibrate() }
                // Both players use the audio device clock: one tone, then the recording.
                guard next.play(atTime: next.deviceCurrentTime + toneDuration) else {
                    throw PlaybackError.unableToPlay
                }
                cueTask = nil
                NSLog("EleRun playing original coach recording: %@", url.lastPathComponent)
            } catch {
                // A canceled decode must never stop or unduck a newer, higher-priority cue.
                guard playbackID == id else { return }
                cancelPlayback()
                releaseAudio()
                if !(error is CancellationError) {
                    NSLog("EleRun could not play an original workout recording.")
                    onFailure?()
                }
            }
        }
    }

    private func recording(for cue: CoachCue) -> URL? {
        let urls = cue.recordingNames.compactMap { name -> URL? in
            let resource = "\(options.selectedCoach.rawValue)_\(name)"
            return Bundle.main.url(forResource: resource, withExtension: "mp3", subdirectory: "Voice")
                ?? Bundle.main.url(forResource: resource, withExtension: "mp3")
                ?? Bundle.main.url(forResource: resource, withExtension: "mp3", subdirectory: "Resources/Voice")
        }
        let available = urls.filter { !recentRecordings.contains($0.lastPathComponent) }
        let pool: [URL]
        if !available.isEmpty { pool = available }
        else {
            // Once every variant was used, rotate the oldest instead of alternating two clips.
            let oldest = urls.min {
                (recentRecordings.lastIndex(of: $0.lastPathComponent) ?? -1)
                    < (recentRecordings.lastIndex(of: $1.lastPathComponent) ?? -1)
            }
            pool = oldest.map { [$0] } ?? []
        }
        guard let url = pool.randomElement() ?? urls.first else { return nil }
        recentRecordings.append(url.lastPathComponent)
        recentRecordings = Array(recentRecordings.suffix(60))
        UserDefaults.standard.set(recentRecordings, forKey: "coach.recentRecordings")
        return url
    }

    func resumePermission() { interrupted = false; routeBlocked = false }
    func stop() { cancelPlayback(); releaseAudio() }

    private func cancelPlayback() {
        playbackID = nil
        cueTask?.cancel()
        cueTask = nil
        let previous = player
        player = nil
        previous?.stop()
        alerts.stop()
    }

    private func beginCueBackgroundTask() {
        guard backgroundTask == .invalid else { return }
        // Finishes an audible cue already in progress; never loops silent audio.
        backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "Workout cue") { [weak self] in
            Task { @MainActor in self?.stop() }
        }
    }

    private func releaseAudio() {
        if audioActive {
            do {
                try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            } catch {
                NSLog("EleRun could not release its coaching audio session: %@", error.localizedDescription)
            }
            audioActive = false
        }
        if backgroundTask != .invalid {
            UIApplication.shared.endBackgroundTask(backgroundTask)
            backgroundTask = .invalid
        }
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let id = ObjectIdentifier(player)
        Task { @MainActor in self.finished(id, successfully: flag) }
    }

    nonisolated func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: (any Error)?) {
        let id = ObjectIdentifier(player)
        Task { @MainActor in self.finished(id, successfully: false) }
    }

    private func finished(_ id: ObjectIdentifier, successfully: Bool) {
        guard player.map(ObjectIdentifier.init) == id else { return }
        player = nil
        releaseAudio()
        if !successfully { onFailure?() }
    }

    private enum PlaybackError: Error { case missingRecording, unableToPlay }
}
