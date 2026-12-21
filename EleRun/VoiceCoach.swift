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
    private var pendingSpeechIsChatty: Bool?
    private var playingSpeechIsChatty = false
    private var audioActive = false
    private var returning = false
    private var memory = CoachMemory()
    private var plannedJog = false
    private var interrupted = false
    private var routeBlocked = false
    private var hasJogged = false
    /// After an interval session's first hard effort, walks are recoveries, not the start.
    private var afterEffort = false
    private var backgroundTask = UIBackgroundTaskIdentifier.invalid
    private let history = CoachPlaybackHistory()
    private var quietUntil = Date.distantPast
    private let cueGap: TimeInterval = 3
    private let optionalGap: TimeInterval = 12
    private var options = WorkoutOptions()
    var onInterruption: (() -> Void)?
    var onRouteLoss: (() -> Void)?
    var onFailure: ((any Error) -> Void)?
    var onSuccess: (() -> Void)?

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

    func begin(_ options: WorkoutOptions, plan: TrainingPlan? = nil, memory: CoachMemory = .init()) {
        stop()
        self.options = options
        self.memory = memory
        returning = plan?.adjustment == .returning || (options.focus == .adaptive && memory.approach == .returning)
        plannedJog = (plan?.jogSeconds ?? 0) > 0
        interrupted = false
        routeBlocked = false
        hasJogged = false
        afterEffort = false
    }

    func pause(automatic: Bool) {
        guard options.chatty else { return }
        play(automatic ? .autoPaused : .paused, priority: true, requiresChatty: true)
    }

    func resume(automatic: Bool) {
        guard options.chatty else { return }
        play(automatic ? .autoResumed : .resumed, priority: true, requiresChatty: true)
    }

    func transition(_ phase: WorkoutPhase, firstWarmUpRemaining: Double? = nil) {
        if let remaining = firstWarmUpRemaining,
           let name = memory.opening(options: options, first: phase, remaining: remaining),
           let clip = CoachRecordingLibrary.recordingURL(named: name, coach: options.selectedCoach) {
            play(.warmup, vibrate: true, priority: true, recording: clip, requiresChatty: true)
            return
        }
        if phase.isHard {
            // Every recorded jog and walk line asks for an easy pace, so a hard effort gets
            // the transition tone and haptic only, with or without voice.
            afterEffort = true
            if phase.resolvedKind == .jog { hasJogged = true }
            alerts.vibrate()
            guard !interrupted, !routeBlocked else { return }
            playTransitionTone()
            return
        }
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
        default: cue = hasJogged || afterEffort ? ([CoachCue.walk, .walkEarned].randomElement() ?? .walk) : .startEasy
        }
        play(cue, vibrate: true, priority: true, toneWhenVoiceOff: true)
    }

    func finish() { play(.done, vibrate: true, priority: true, toneWhenVoiceOff: true) }

    func upcomingChange(secondsUntilChange: Double) {
        guard options.chatty else { return }
        // Short warning only if it can finish before the next segment. Never queue
        // it behind another cue, where it would become stale.
        guard cueTask == nil, player == nil, Date.now >= quietUntil,
              let url = recording(for: [.almost], required: true) else { return }
        play(.almost, recording: url, deadline: .now.addingTimeInterval(secondsUntilChange), requiresChatty: true)
    }

    func preview() { play(.sample, priority: true) }
    func playNote(_ url: URL) { play(.done, priority: true, recording: url) }

    @discardableResult
    func progress(_ cue: CoachCue) -> Bool {
        guard options.chatty, canEncourage,
              let url = recording(for: [cue], required: false) else { return false }
        play(cue, recording: url, requiresChatty: true)
        return true
    }

    @discardableResult
    func encourage(phase: WorkoutPhase, adjustment: TrainingAdjustment?, uphill: Bool, recovering: Bool) -> Bool {
        guard options.chatty, canEncourage, !phase.isHard else { return false }
        let choices = memory.cues(focus: options.focus, phase: phase, adjustment: adjustment,
                                  mode: options.mode, uphill: uphill, recovering: recovering)
        guard let url = recording(for: choices, required: false) else { return false }
        play(choices.first ?? .easyReminder, recording: url, requiresChatty: true)
        return true
    }

    private var canEncourage: Bool {
        cueTask == nil && player == nil && options.voice && !interrupted && !routeBlocked
            && Date.now >= quietUntil.addingTimeInterval(optionalGap - cueGap)
    }

    private func play(_ cue: CoachCue, vibrate: Bool = false, priority: Bool = false,
                      toneWhenVoiceOff: Bool = false, recording selectedURL: URL? = nil,
                      deadline: Date? = nil, requiresChatty: Bool = false) {
        // Segment feedback belongs to the timer event, not delayed audio playback.
        if vibrate { alerts.vibrate() }
        guard !interrupted, !routeBlocked, !requiresChatty || options.chatty else { return }
        guard options.voice else {
            if toneWhenVoiceOff { playTransitionTone() }
            return
        }
        if cueTask != nil || player != nil {
            guard priority else { return }
            // Replace an obsolete pending cue, but let already-spoken words finish.
            cueTask?.cancel()
            cueTask = nil
        } else if !priority && Date.now < quietUntil { return }
        let id = UUID()
        let voice = options.selectedCoach
        playbackID = id
        pendingSpeechIsChatty = requiresChatty
        // Acquire protection synchronously: completion stops outdoor sensors
        // immediately after requesting this cue, before asynchronous decoding.
        beginCueBackgroundTask()
        cueTask = Task { [weak self] in
            guard let self else { return }
            do {
                while player != nil || Date.now < quietUntil {
                    try await Task.sleep(for: .milliseconds(100))
                }
                try Task.checkCancellation()
                guard let url = selectedURL ?? recording(for: [cue], required: true) else {
                    throw PlaybackError.missingRecording
                }
                // File decoding and the small voice lift never run on the UI/audio callback queue.
                let data = try await Task.detached(priority: .userInitiated) {
                    try CoachAudio.enhancedRecording(at: url, coach: voice)
                }.value
                try Task.checkCancellation()
                guard playbackID == id else { return }
                let next = try AVAudioPlayer(data: data)
                next.volume = Float(min(1, max(0.2, options.voiceVolume)))
                next.delegate = self
                if let deadline, Date.now.addingTimeInterval(next.duration + cueGap + 0.22) > deadline {
                    cueTask = nil
                    pendingSpeechIsChatty = nil
                    playbackID = nil
                    releaseAudio()
                    return
                }
                let audio = AVAudioSession.sharedInstance()
                // Pause spoken audio during the cue; music only ducks until deactivation.
                try audio.setCategory(.playback, mode: .voicePrompt, options: [.interruptSpokenAudioAndMixWithOthers, .duckOthers])
                try audio.setActive(true)
                audioActive = true
                guard next.prepareToPlay() else { throw PlaybackError.unableToPlay }
                player = next
                playingSpeechIsChatty = requiresChatty
                let toneDuration = try alerts.play()
                // Both players use the audio device clock: one tone, then the recording.
                guard next.play(atTime: next.deviceCurrentTime + toneDuration) else {
                    throw PlaybackError.unableToPlay
                }
                try await Task.sleep(for: .seconds(toneDuration))
                try Task.checkCancellation()
                guard playbackID == id else { return }
                history.played(url, coach: voice)
                cueTask = nil
                pendingSpeechIsChatty = nil
                if player == nil { releaseAudio() }
                NSLog("EleRun playing original coach recording: %@", url.lastPathComponent)
            } catch {
                // A canceled decode must never stop or unduck a newer, higher-priority cue.
                guard playbackID == id else { return }
                cancelPlayback()
                releaseAudio()
                if !(error is CancellationError) { onFailure?(error) }
            }
        }
    }

    private func playTransitionTone() {
        // Only current phase/finish events call this path. Never select, consume
        // or queue a spoken recording while voice is off.
        cancelPlayback()
        let id = UUID()
        playbackID = id
        beginCueBackgroundTask()
        do {
            let audio = AVAudioSession.sharedInstance()
            try audio.setCategory(.playback, mode: .voicePrompt, options: [.interruptSpokenAudioAndMixWithOthers, .duckOthers])
            try audio.setActive(true)
            audioActive = true
            let duration = try alerts.play(volume: 0.8)
            cueTask = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(duration)) }
                catch { return }
                guard let self, playbackID == id else { return }
                alerts.stop()
                playbackID = nil
                cueTask = nil
                releaseAudio()
                onSuccess?()
            }
        } catch {
            guard playbackID == id else { return }
            cancelPlayback()
            releaseAudio()
            onFailure?(error)
        }
    }

    private func recording(for cues: [CoachCue], required: Bool) -> URL? {
        let voice = options.selectedCoach
        let names = cues.flatMap { CoachRecordingLibrary.recordingNames(for: $0, coach: voice) }
        let urls = Set(names).compactMap { name in
            CoachRecordingLibrary.recordingURL(named: name, coach: voice)
        }
        return history.choose(from: urls, coach: options.selectedCoach, required: required)
    }

    func updateCoaching(_ updated: WorkoutOptions) {
        let coachChanged = options.selectedCoach != updated.selectedCoach
        let muting = options.voice && !updated.voice
        let quieting = options.chatty && !updated.chatty
        options.voice = updated.voice
        options.coachVoice = updated.coachVoice
        options.chatty = updated.chatty
        options.focus = updated.focus
        // Keep volume, routing, phase history and quiet gaps. Never begin or replay a cue.
        if muting || (coachChanged && (pendingSpeechIsChatty != nil || player != nil)) {
            stop()
            return
        }
        guard quieting else { return }
        // Cancel optional speech only; an essential cue or standalone tone continues.
        if pendingSpeechIsChatty == true {
            playbackID = nil
            cueTask?.cancel()
            cueTask = nil
            pendingSpeechIsChatty = nil
        }
        if playingSpeechIsChatty {
            player?.stop()
            player = nil
            playingSpeechIsChatty = false
            alerts.stop()
            quietUntil = max(quietUntil, Date.now.addingTimeInterval(cueGap))
        }
        if player == nil && cueTask == nil { releaseAudio() }
    }

    func resumePermission() { interrupted = false; routeBlocked = false }
    func stop() { cancelPlayback(); releaseAudio() }

    private func cancelPlayback() {
        playbackID = nil
        cueTask?.cancel()
        cueTask = nil
        pendingSpeechIsChatty = nil
        playingSpeechIsChatty = false
        let previous = player
        player = nil
        previous?.stop()
        alerts.stop()
    }

    private func beginCueBackgroundTask() {
        guard backgroundTask == .invalid else { return }
        // Covers loading and finishing one audible cue; never loops silent audio.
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
        // A priority cue may already be waiting for the previous recording's
        // quiet gap. Keep its protection until it plays, fails or is canceled.
        if cueTask == nil, player == nil, backgroundTask != .invalid {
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
        Task { @MainActor in self.finished(id, successfully: false, error: error) }
    }

    private func finished(_ id: ObjectIdentifier, successfully: Bool, error: (any Error)? = nil) {
        guard player.map(ObjectIdentifier.init) == id else { return }
        player = nil
        playingSpeechIsChatty = false
        quietUntil = .now.addingTimeInterval(cueGap)
        releaseAudio()
        if successfully { onSuccess?() }
        else { onFailure?(error ?? PlaybackError.unableToPlay) }
    }

    private enum PlaybackError: Error { case missingRecording, unableToPlay }
}
