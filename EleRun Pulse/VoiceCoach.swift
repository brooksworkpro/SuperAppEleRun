import AVFoundation
import AudioToolbox
import UIKit

@MainActor
final class VoiceCoach: NSObject, AVSpeechSynthesizerDelegate {
    private let synthesizer = AVSpeechSynthesizer()
    private var used: Set<String> = []
    private var notifications: [NSObjectProtocol] = []
    private var interrupted = false
    private var allowAfterInterruption = true
    var options = WorkoutOptions()
    var onInterruption: (() -> Void)?
    var onRouteLoss: (() -> Void)?

    override init() {
        super.init()
        synthesizer.delegate = self
        let center = NotificationCenter.default
        notifications.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let began = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt) == AVAudioSession.InterruptionType.began.rawValue
            let resume = AVAudioSession.InterruptionOptions(rawValue: note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0).contains(.shouldResume)
            Task { @MainActor in
                self?.interrupted = began
                self?.allowAfterInterruption = began ? false : resume
                if began { self?.stop(); self?.onInterruption?() }
            }
        })
        notifications.append(center.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] note in
            let lost = (note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt) == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue
            if lost { Task { @MainActor in self?.allowAfterInterruption = false; self?.stop(); self?.onRouteLoss?() } }
        })
        notifications.append(center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.stop(); self?.onInterruption?() }
        })
    }

    func begin(_ options: WorkoutOptions) {
        self.options = options
        used.removeAll()
        interrupted = false
        allowAfterInterruption = true
    }

    func speak(_ text: String, priority: Bool = false) {
        guard options.voice, !interrupted, allowAfterInterruption else { return }
        if synthesizer.isSpeaking {
            if priority { synthesizer.stopSpeaking(at: .immediate) } else { return }
        }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .voicePrompt, options: [.duckOthers, .mixWithOthers])
            try session.setActive(true)
            let utterance = AVSpeechUtterance(string: text)
            utterance.voice = options.voiceIdentifier.flatMap(AVSpeechSynthesisVoice.init(identifier:)) ?? AVSpeechSynthesisVoice(language: "en-US")
            utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.91
            utterance.volume = Float(min(1, max(0, options.voiceVolume)))
            synthesizer.speak(utterance)
        } catch {
            NSLog("EleRun voice unavailable; visual workout cues remain available.")
            releaseAudio()
        }
    }

    func transition(_ phase: WorkoutPhase) {
        tone()
        let choices: [String]
        switch phase.title {
        case "Easy jog": choices = ["Time for an easy jog. Keep it conversational, and walk whenever you need to.", "Ease into your jog. Relax your shoulders and leave enough breath for a chat.", "Your next easy jog starts now. Comfortable effort matters more than speed."]
        case "Walk": choices = ["And walk. Take your time, and let your breathing settle.", "Walking break. There is no need to rush your recovery.", "Return to a comfortable walk. Walking is part of your workout, not a setback."]
        case "Warm up": choices = ["Let's begin with a gentle walk. Give yourself time to warm up.", "Start with easy walking. Today is about finding a comfortable rhythm."]
        case "Cool down": choices = ["Cool down time. Walk slowly and let your breathing settle.", "Ease into your cool-down walk. You can finish sooner if you need to."]
        default: choices = [phase.cue]
        }
        speak(unique(choices), priority: true)
    }

    func encourage() { speak(unique(CoachPhrases.encouragement)) }
    private func unique(_ choices: [String]) -> String {
        let available = choices.filter { !used.contains($0) }
        let result = (available.isEmpty ? choices : available).randomElement() ?? "Keep it comfortable."
        used.insert(result)
        return result
    }
    func tone() {
        guard options.voice else { return }
        AudioServicesPlaySystemSound(1113)
        if UIApplication.shared.applicationState == .active { UIImpactFeedbackGenerator(style: .soft).impactOccurred() }
    }
    func resumePermission() { interrupted = false; allowAfterInterruption = true }
    func stop() { synthesizer.stopSpeaking(at: .immediate); releaseAudio() }
    private func releaseAudio() {
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in if !self.synthesizer.isSpeaking { self.releaseAudio() } }
    }
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in if !self.synthesizer.isSpeaking { self.releaseAudio() } }
    }
}

enum CoachPhrases {
    // 216 distinct, evidence-safe combinations. No claims of measured health improvement.
    static let encouragement: [String] = openings.flatMap { start in reminders.map { start + " " + $0 } }
    private static let openings = [
        "Take a moment to check in with yourself.", "Settle into your own rhythm.",
        "This is your workout, at your pace.", "There is no race to win here.",
        "A steady habit can start with a small step.", "Give yourself room to move comfortably.",
        "You can make this session gentler.", "Notice how your breathing feels right now.",
        "Let today's effort fit today's energy.", "There is no need to match anyone else.",
        "Your plan is a guide, not a demand.", "You are allowed to take a break."
    ]
    private static let reminders = [
        "If talking feels difficult, slow to a walk and recover at your own pace.",
        "Let your shoulders relax and keep your hands loose. Comfortable movement is enough.",
        "Walking is part of the plan. There is no need to earn your next rest.",
        "A hill can change the effort. Shorten your steps or walk rather than chasing a speed.",
        "Look ahead and choose safe footing. Put your surroundings ahead of the numbers.",
        "You can repeat a comfortable session rather than making every workout harder.",
        "If you feel unwell, stop. Never use this coach to decide whether a symptom is safe.",
        "Let your arms swing naturally and find a stride that feels relaxed.",
        "Give yourself time to recover between jogs. The next interval is always optional.",
        "If the weather feels too hot or cold, shortening the session is a reasonable choice.",
        "Keep enough breath for conversation. Your pace does not need to impress anyone.",
        "Check your path before looking at your phone. The workout screen can wait.",
        "Rest days belong in a sustainable routine. There is no missed workout to repay.",
        "Notice tension in your jaw or hands and let it go if that feels comfortable.",
        "You can slow down now instead of waiting until the next walking interval.",
        "Keep the effort manageable. A shorter comfortable workout still belongs in your journal.",
        "If you need water or a break, pause the session. Your timer will wait for you.",
        "Use your own comfort as the guide, not a pace recorded on a different day."
    ]
}
