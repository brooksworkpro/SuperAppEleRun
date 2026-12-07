import SwiftUI

// Disposable runtime previews. No new entry point and no disk/defaults/backup writes.
private struct ColorwayReviewCase: Identifiable {
    let id: String
}

struct RunOneColorwayPreviewLink: ViewModifier {
    @State private var scenario: ColorwayReviewCase?
    func body(content: Content) -> some View {
        content
            .onOpenURL { url in
                guard url.scheme == "elerun", url.host == "colorway-review" else { return }
                scenario = ColorwayReviewCase(id: url.lastPathComponent)
            }
            .fullScreenCover(item: $scenario) { value in
                ColorwayReviewScreen(mode: value.id)
            }
    }
}

private struct ColorwayReviewScreen: View {
    let mode: String
    @State private var store: EleRunStore
    private let record: WorkoutRecord
    private let receipt: WorkoutSaveReceipt
    private let theme = AppColorway.all.first { $0.id == "Sunrise" }!

    init(mode: String) {
        self.mode = mode
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        var state = SavedState(profile: .sample)
        state.profile.name = "Morgan"
        state.profile.runDays = [calendar.component(.weekday, from: today)]
        state.preferences = RunnerPreferences()
        state.runnerVault = RunnerVault()
        state.runnerVault?.body = .female
        state.runnerVault?.soundEnabled = false
        state.runnerVault?.celebratedThemes = ["Ember"]
        for step in RunnerUnlockPath.all.prefix(6) { state.runnerVault?.record(step) }
        state.workouts = (0..<21).map { offset in
            let date = calendar.date(byAdding: .day, value: offset - 20, to: today)!
            var record = WorkoutRecord(date: date, title: "Walk & jog", seconds: 1200,
                                       distanceKM: 2.1, effort: .moderate)
            if offset == 20 {
                let config = TrainingConfiguration(kind: .walkRun, minutes: 20, days: state.profile.runDays!)
                let plan = TrainingPlan(stage: 1, title: "Walk & jog", reason: "Keep it conversational.",
                                        phases: WorkoutKind.walkRun.phases, configuration: config)
                record.training = TrainingFeedback(stage: 1, plannedSeconds: 1200, feeling: .justRight, plan: plan)
            }
            return record
        }
        record = state.workouts.last!
        receipt = WorkoutSaveReceipt(workoutID: record.id, showsSummary: true,
                                     unlocks: [RunnerUnlockPath.step("Sunrise")!], medals: [],
                                     levelMessage: nil, pendingRewards: [])
        _store = State(initialValue: EleRunStore(colorwayReview: state))
    }

    var body: some View {
        content.environment(store)
            .environment(\.accessibilityReduceMotion, mode == "reduced")
            .preferredColorScheme(.dark)
    }

    @ViewBuilder private var content: some View {
        if mode == "flow" {
            WorkoutFinishFlow(colorwayReview: record, receipt: receipt)
        } else {
            ColorwayMoment(theme: theme)
        }
    }
}
