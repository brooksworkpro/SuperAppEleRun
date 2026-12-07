#if DEBUG
import SwiftUI

@main
struct EleRunApp: App {
    var body: some Scene {
        WindowGroup { Step8VisualReview().preferredColorScheme(.dark) }
    }
}

private enum VisualCase: String, CaseIterable, Identifiable {
    case sample = "Plan · sample", fresh = "Plan · fresh", paused = "Plan · paused", walk = "Plan · walk", metric = "Plan · metric"
    case accessibility = "Plan · accessibility", today = "Day · today", future = "Day · future", rest = "Day · rest", symptoms = "Day · symptoms"
    case history = "Saved workouts", route = "Today thumbnail", awards = "Awards", colorway = "Colorway moment"
    var id: String { rawValue }
}

private struct Step8VisualReview: View {
    @State private var selected: VisualCase = .sample
    var body: some View {
        VisualCaseView(selection: selected).id(selected)
            .safeAreaInset(edge: .top) {
                Menu {
                    ForEach(VisualCase.allCases) { choice in
                        Button(choice.rawValue) { selected = choice }
                    }
                } label: { Label(selected.rawValue, systemImage: "eye").frame(maxWidth: .infinity, minHeight: 36) }
                    .font(.caption).background(.black)
            }
    }
}

private struct VisualCaseView: View {
    let selection: VisualCase
    @State private var store: EleRunStore
    init(selection: VisualCase) {
        self.selection = selection
        _store = State(initialValue: EleRunStore(visualReview: Self.fixture(selection)))
    }
    var body: some View {
        content.environment(store)
            .dynamicTypeSize(selection == .accessibility ? .accessibility3 : .large)
    }
    @ViewBuilder private var content: some View {
        switch selection {
        case .today: NavigationStack { PlanDayView(date: .now, scheduled: true) }
        case .future: NavigationStack { PlanDayView(date: Date.now.addingTimeInterval(172800), scheduled: true) }
        case .rest: NavigationStack { PlanDayView(date: Date.now.addingTimeInterval(86400), scheduled: false) }
        case .symptoms: NavigationStack { PlanDayView(date: .now, scheduled: true) }
        case .history: NavigationStack { SavedWorkoutsView() }
        case .route: NavigationStack { TodayWorkoutRow(workout: store.workouts[0], units: .imperial).padding(20).emberScreen() }
        case .awards: AwardsView()
        case .colorway: ColorwayMoment(theme: AppColorway.all[1])
        default: PlanView()
        }
    }
    private static func fixture(_ selection: VisualCase) -> SavedState {
        var state = SavedState(profile: .sample)
        state.isDemo = true
        state.profile.runDays = [1, 2, 3, 4, 5, 6, 7]
        state.profile.sessionMinutes = 30
        var preferences = RunnerPreferences()
        preferences.planPaused = selection == .paused
        preferences.preferredWorkout = selection == .walk ? .walk : .walkRun
        preferences.units = selection == .metric ? .metric : .imperial
        state.preferences = preferences
        if selection == .fresh { state.profile = .fresh; state.isDemo = false; return state }
        state.workouts = (0..<5).map { index in
            WorkoutRecord(date: Date.now.addingTimeInterval(-Double(index) * 2_592_000), title: index == 1 ? "Easy walk" : "Walk & jog",
                          seconds: 1800, distanceKM: index == 2 ? nil : 3.2, effort: .moderate)
        }
        let coords: [(Double, Double)] = [(37, -122), (37.001, -122.001), (37.002, -122.001), (37.002, -122.003),
                                         (37.001, -122.004), (37, -122.003), (37.001, -122.002), (37.002, -122.003)]
        let kinds = ["Warm up", "Warm up", "Easy jog", "Easy jog", "Walk", "Walk", "Cool down", "Cool down"]
        let points = coords.enumerated().map { index, coordinate in
            RoutePoint(latitude: coordinate.0, longitude: coordinate.1, accuracy: 5,
                       date: Date.now.addingTimeInterval(Double(index) * 10), elapsed: Double(index) * 10,
                       segment: index < 6 ? 0 : 1, phase: kinds[index])
        }
        state.workouts[0].capture = WorkoutCapture(mode: .outdoor, points: points)
        if selection == .symptoms {
            state.checkIns = [WeeklyCheckIn(date: .now.addingTimeInterval(-10), energy: 3, recovery: "Normal", restingHR: 62,
                                           warningSymptoms: true, note: "")]
        }
        return state
    }
}
#endif
