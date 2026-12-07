import SwiftUI

struct RunTwoPreviewLink: ViewModifier {
    @State private var opened = false
    func body(content: Content) -> some View {
        content.overlay(alignment: .topLeading) {
            Button("Review colorway") { opened = true }.buttonStyle(.borderedProminent)
        }.fullScreenCover(isPresented: $opened) { RunTwoPreview() }
            .task { try? await Task.sleep(for: .seconds(1)); opened = true }
    }
}

private struct RunTwoPreview: View {
    @Environment(\.dismiss) private var dismiss
    @State private var mode: String? = "reduced"
    var body: some View {
        VStack(spacing: 24) {
            Button("Moment") { mode = "moment" }
            Button("Reduced moment") { mode = "reduced" }
            Button("Summary and flow") { mode = "flow" }
            Button("Close review") { dismiss() }
        }.buttonStyle(.borderedProminent)
            .fullScreenCover(isPresented: Binding(get: { mode != nil }, set: { if !$0 { mode = nil } })) {
                RunTwoFixture(mode: mode ?? "moment")
            }
    }
}

private struct RunTwoFixture: View {
    let mode: String
    @State private var store: EleRunStore
    private let record: WorkoutRecord
    private let receipt: WorkoutSaveReceipt
    init(mode: String) {
        self.mode = mode
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let day = calendar.component(.weekday, from: today)
        let configuration = TrainingConfiguration(kind: .walkRun, minutes: 20, days: [day])
        let plan = TrainingPlan(stage: 1, title: "Walk & jog", reason: "Review session", phases: [], configuration: configuration)
        var state = SavedState(profile: .fresh)
        var vault = RunnerVault()
        for step in RunnerUnlockPath.all.prefix(7) { vault.record(step) }
        vault.celebratedThemes = ["Ember"]
        vault.soundEnabled = false
        state.runnerVault = vault
        var prefs = RunnerPreferences()
        prefs.appTheme = "Ember"
        state.preferences = prefs
        record = WorkoutRecord(date: today.addingTimeInterval(3600), title: "Walk & jog", seconds: 1200, distanceKM: 2, effort: .moderate,
            training: TrainingFeedback(stage: 1, plannedSeconds: 1200, feeling: .justRight, plan: plan))
        state.workouts = [record]
        _store = State(initialValue: EleRunStore(runTwoPreview: state))
        receipt = WorkoutSaveReceipt(workoutID: record.id, showsSummary: true,
            unlocks: [RunnerUnlockPath.step("Sunrise")!], medals: [], levelMessage: nil, pendingRewards: [])
    }
    var body: some View {
        Group {
            if mode == "flow" { WorkoutFinishFlow(runTwoPreview: record, receipt: receipt) }
            else { ColorwayMoment(theme: AppColorway.all.first { $0.id == "Sunrise" }!, previewReduceMotion: mode == "reduced") }
        }.environment(store).preferredColorScheme(.dark)
    }
}
