import SwiftUI

struct FirstRunFlow: View {
    let entry: FirstRunPresentation.Entry
    let close: () -> Void
    @Environment(EleRunStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var draft = FirstRunDraft()
    @State private var setupPath: [SetupPage] = []
    @State private var resultPath: [ResultPage] = []
    @State private var saved = false
    @State private var saveError: String?
    @State private var errorAttempt = 0
    @State private var revealed = false
    private enum SetupPage: Hashable { case about, body, heart, activity, account }
    private enum ResultPage: Hashable { case plan }

    var body: some View {
        ZStack {
            if saved { resultStage.transition(.opacity) }
            else { setupStage.transition(.opacity) }
        }
        .emberScreen().preferredColorScheme(.dark)
        .interactiveDismissDisabled()
        .onAppear { BrandPalette.shared.name = "Ember" }
        .onDisappear {
            let name = store.preferences.appTheme
            let theme = AppColorway.all.first { $0.name == name }
            BrandPalette.shared.name = theme.map { store.runnerVault.owns($0) ? name : "Ember" } ?? "Ember"
        }
        .onChange(of: store.needsProfileSetup) { _, needsSetup in
            if !needsSetup && !saved { close() }
        }
    }

    private var setupStage: some View {
        NavigationStack(path: $setupPath) {
            Group {
                if entry == .welcome {
                    FirstRunWelcome(start: { setupPath.append(.about) }, account: { setupPath.append(.account) }, close: close)
                } else { about }
            }
            .navigationDestination(for: SetupPage.self) { page in
                switch page {
                case .about: about
                case .body: FirstRunBody(draft: draft, back: back, next: { setupPath.append(.heart) })
                case .heart: FirstRunHeart(draft: draft, back: back, next: { setupPath.append(.activity) })
                case .activity:
                    FirstRunActivity(draft: draft, error: saveError, errorAttempt: errorAttempt, back: back, save: save)
                case .account:
                    AccountBackupView().toolbar(.visible, for: .navigationBar)
                        .toolbar { ToolbarItem(placement: .topBarLeading) { AppBackButton { back() } } }
                }
            }
        }
    }
    private var about: some View {
        FirstRunAbout(draft: draft, back: back, next: { setupPath.append(.body) })
    }
    private var resultStage: some View {
        NavigationStack(path: $resultPath) {
            FirstRunResult(alreadyRevealed: revealed, buildPlan: {
                revealed = true
                resultPath.append(.plan)
            })
            .navigationDestination(for: ResultPage.self) { _ in
                FirstRunPlan(back: { resultPath.removeLast() }, finish: close)
            }
        }
    }
    private func back() {
        if setupPath.isEmpty { close() } else { setupPath.removeLast() }
    }
    private func save() {
        guard store.state.isDemo else { close(); return }
        if draft.save(to: store) {
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) { saved = true }
        } else {
            saveError = store.errorMessage ?? "Your profile couldn’t be saved. Please try again."
            errorAttempt += 1
        }
    }
}
