import ActivityKit
import AppIntents

struct SetWorkoutPausedIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Pause or Resume EleRun Workout"
    static let description = IntentDescription("Changes the pause state of the current EleRun workout.")
    @Parameter(title: "Session ID") var sessionID: String
    @Parameter(title: "Paused") var paused: Bool

    init() {}
    init(sessionID: String, paused: Bool) {
        self.sessionID = sessionID
        self.paused = paused
    }
    func perform() async throws -> some IntentResult {
        // LiveActivityIntent executes in the app process, including when invoked from the extension.
        #if !WIDGET_EXTENSION
        await MainActor.run {
            let journal = EleRunStore.shared
            guard journal.state.activeSession?.id.uuidString == sessionID else { return }
            if let session = journal.state.activeSession { journal.runtime.attach(to: session) }
            journal.setSessionPaused(paused, automatic: false)
        }
        #endif
        return .result()
    }
}
