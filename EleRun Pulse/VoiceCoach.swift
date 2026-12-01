import AVFoundation
import UIKit

@MainActor
final class VoiceCoach: NSObject, AVSpeechSynthesizerDelegate {
    private var synthesizer = AVSpeechSynthesizer()
    private let alerts = WorkoutAlerts()
    private var notifications: [NSObjectProtocol] = []
    private var cueTask: Task<Void, Never>?
    private var activeUtterance: ObjectIdentifier?
    private var interrupted = false
    private var routeBlocked = false
    private var backgroundTask = UIBackgroundTaskIdentifier.invalid
    private var recent = UserDefaults.standard.stringArray(forKey: "coach.recentPhrases") ?? []
    var options = WorkoutOptions()
    var onInterruption: (() -> Void)?
    var onRouteLoss: (() -> Void)?
    var onFailure: (() -> Void)?

    override init() {
        super.init()
        configureSynthesizer()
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
                guard let self else { return }
                self.stop()
                self.synthesizer = AVSpeechSynthesizer()
                self.configureSynthesizer()
                self.onInterruption?()
            }
        })
    }

    private func configureSynthesizer() {
        synthesizer.delegate = self
        synthesizer.usesApplicationAudioSession = true
    }

    func begin(_ options: WorkoutOptions) {
        stop()
        self.options = options
        interrupted = false
        routeBlocked = false
    }

    func speak(_ text: String, priority: Bool = false) {
        play(text: options.voice ? text : nil, alert: false, priority: priority)
    }

    func transition(_ phase: WorkoutPhase) {
        play(text: options.voice ? unique(CoachPhrases.transition(phase)) : nil, alert: true, priority: true)
    }

    func finish() {
        play(text: options.voice ? "Workout complete! You made time for yourself and followed through. Recording is paused. Tap End Workout, review your distance, and choose Finished to save this effort. Take this win with you." : nil, alert: true, priority: true)
    }

    func encourage() { speak(unique(CoachPhrases.encouragement)) }
    func tone() { play(text: nil, alert: true, priority: false) }
    func preview() {
        play(text: options.voice ? "You've made the choice to show up. I'll guide each change with a tone, then my voice. One manageable interval at a time. Let's make this your workout." : nil, alert: true, priority: true)
    }

    private func play(text: String?, alert: Bool, priority: Bool) {
        guard !interrupted, !routeBlocked else { return }
        guard text != nil || alert else { return }
        if cueTask != nil || activeUtterance != nil {
            guard priority else { return }
            cancelPlayback()
        }
        cueTask = Task { [weak self] in
            guard let self else { return }
            do {
                let audio = AVAudioSession.sharedInstance()
                try audio.setCategory(.playback, mode: .voicePrompt,
                    options: [.duckOthers, .interruptSpokenAudioAndMixWithOthers])
                try audio.setActive(true)
                beginCueBackgroundTask()
                if alert {
                    try alerts.play()
                    try await Task.sleep(for: .milliseconds(420))
                }
                try Task.checkCancellation()
                cueTask = nil
                if let text {
                    let utterance = AVSpeechUtterance(string: text)
                    utterance.voice = options.voiceIdentifier.flatMap(AVSpeechSynthesisVoice.init(identifier:))
                        ?? AVSpeechSynthesisVoice(language: "en-US")
                    utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.97
                    utterance.volume = Float(min(1, max(0.2, options.voiceVolume)))
                    activeUtterance = ObjectIdentifier(utterance)
                    synthesizer.speak(utterance)
                } else { releaseAudio() }
            } catch is CancellationError { } catch {
                cueTask = nil
                releaseAudio()
                NSLog("EleRun could not play a workout audio cue.")
                onFailure?()
            }
        }
    }

    private func unique(_ choices: [String]) -> String {
        let available = choices.filter { !recent.contains($0) }
        let result = (available.isEmpty ? choices.filter { $0 != recent.last } : available).randomElement()
            ?? choices.first ?? "One comfortable step at a time."
        recent.append(result)
        recent = Array(recent.suffix(60))
        UserDefaults.standard.set(recent, forKey: "coach.recentPhrases")
        return result
    }

    func resumePermission() { interrupted = false; routeBlocked = false }
    func stop() { cancelPlayback(); releaseAudio() }
    private func cancelPlayback() {
        cueTask?.cancel()
        cueTask = nil
        activeUtterance = nil
        synthesizer.stopSpeaking(at: .immediate)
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
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        if backgroundTask != .invalid {
            UIApplication.shared.endBackgroundTask(backgroundTask)
            backgroundTask = .invalid
        }
    }
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in self.finished(id) }
    }
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in self.finished(id) }
    }
    private func finished(_ id: ObjectIdentifier) {
        guard activeUtterance == id else { return }
        activeUtterance = nil
        releaseAudio()
    }
}
