import AppIntents
import Observation

/// "Start today's session" for Siri, Spotlight and the Action button. It opens the same screen
/// as `elerun://workout`; the timer waits for Start.
struct StartTodaysSession: AppIntent {
    static let title: LocalizedStringResource = "Start today's session"
    static let description = IntentDescription("Opens today's session, ready to start.")
    static let openAppWhenRun = true

    @MainActor func perform() async throws -> some IntentResult {
        StartRequest.shared.ask()
        return .result()
    }
}

struct EleRunShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: StartTodaysSession(),
                    phrases: ["Start today's session in \(.applicationName)",
                              "Start today's \(.applicationName) session",
                              "Start my \(.applicationName) session"],
                    shortTitle: "Start today's session", systemImageName: "figure.run")
    }
}

/// Carries the shortcut to RootView, which may not exist yet when iOS has just launched the app.
@MainActor @Observable
final class StartRequest {
    static let shared = StartRequest()
    private(set) var count = 0
    @ObservationIgnored private var handled = 0

    func ask() { count += 1 }
    /// True once for each request.
    func take() -> Bool {
        defer { handled = count }
        return count > handled
    }
}
