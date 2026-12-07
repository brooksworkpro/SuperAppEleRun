#if DEBUG
import SwiftUI

@main
struct FixRoundReviewApp: App {
    var body: some Scene {
        WindowGroup { FixRoundReviewMenu().preferredColorScheme(.dark).tint(RunStyle.orange) }
    }
}

private struct ReviewCase: Identifiable {
    let id: String
}

private struct FixRoundReviewMenu: View {
    @State private var selection: ReviewCase?
    private let cases = ["Plan fresh", "Plan Walk-only", "Plan metric", "Plan accessibility", "Later day", "Rest day", "Symptoms hold", "See all", "Route thumbnails", "Your runner", "New colorway", "New colorway reduced", "Awards fresh"]
    var body: some View {
        NavigationStack {
            List(cases, id: \.self) { value in
                Button(value) { selection = ReviewCase(id: value) }
            }.navigationTitle("Non-saving checks")
        }
        .fullScreenCover(item: $selection) { item in
            ReviewScreen(name: item.id).id(item.id)
        }
        .onOpenURL { url in
            guard url.host == "visual-review", let name = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "case" })?.value else { return }
            selection = nil
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(350))
                selection = ReviewCase(id: name)
            }
        }
    }
}

private struct ReviewScreen: View {
    @Environment(\.dismiss) private var dismiss
    let name: String
    @State private var store: EleRunStore
    @State private var tips = TipJarStore()
    @State private var backup = CloudBackupStore()
    init(name: String) {
        self.name = name
        var state = SavedState(profile: .fresh)
        state.profile.runDays = [1,2,3,4,5,6,7]
        state.preferences = RunnerPreferences()
        state.runnerVault = RunnerVault()
        if name == "Your runner" {
            state.profile.name = "Morgan"
            state.runnerVault?.body = .female
            for step in RunnerUnlockPath.all.prefix(7) { state.runnerVault?.record(step) }
            state.fitnessResults = [.init(date: .now.addingTimeInterval(-60), vo2max: 38, source: "Measured")]
        }
        if name == "Plan Walk-only" { state.preferences?.preferredWorkout = .walk }
        if name == "Plan metric" { state.preferences?.units = .metric }
        if name == "Symptoms hold" {
            state.checkIns = [.init(date: .now, energy: 3, recovery: "Ready", restingHR: 65, warningSymptoms: true, note: "")]
        }
        if ["Plan metric", "See all", "Route thumbnails"].contains(name) {
            state.workouts = Self.workouts
        }
        _store = State(initialValue: EleRunStore(visualReview: state))
    }
    var body: some View {
        content
            .environment(store).environment(tips).environment(backup)
            .environment(\.dynamicTypeSize, name == "Plan accessibility" ? .accessibility3 : .large)
            .overlay(alignment: .topTrailing) {
                if !name.hasPrefix("New colorway") {
                    Button("Review menu") { dismiss() }.font(.caption).padding(10).background(.black, in: Capsule()).padding(.trailing, 12)
                }
            }
    }
    @ViewBuilder private var content: some View {
        switch name {
        case "Plan fresh", "Plan Walk-only", "Plan metric", "Plan accessibility": PlanView()
        case "Later day": NavigationStack { PlanDayView(date: Calendar.current.date(byAdding: .day, value: 2, to: .now)!, scheduled: true) }
        case "Rest day": NavigationStack { PlanDayView(date: Calendar.current.date(byAdding: .day, value: 1, to: .now)!, scheduled: false) }
        case "Symptoms hold": NavigationStack { PlanDayView(date: .now, scheduled: true) }
        case "See all": NavigationStack { SavedWorkoutsView() }
        case "Route thumbnails":
            NavigationStack {
                VStack(spacing: 24) {
                    ForEach(Self.workouts) { TodayWorkoutRow(workout: $0, units: .metric) }
                    ForEach(Self.workouts) { TodayRouteThumbnail(workout: $0, size: 64) }
                }.padding(20).emberScreen().navigationTitle("Route thumbnails")
            }
        case "Your runner": NavigationStack { RunnerCustomizer() }
        case "New colorway", "New colorway reduced": ColorwayMoment(theme: AppColorway.all[1])
        case "Awards fresh": AwardsView()
        default: EmptyView()
        }
    }
    private static var workouts: [WorkoutRecord] {
        let date = Date.now.addingTimeInterval(-3600)
        var capture = WorkoutCapture(mode: .outdoor)
        var points: [RoutePoint] = []
        for i in 0..<30 {
            let latitude = 37.7 + sin(Double(i) / 5) * 0.001
            let longitude = -122.4 + Double(i) * 0.0001
            let elapsed = Double(i) * 10
            let phase = i < 15 ? "Easy jog" : "Walk"
            points.append(RoutePoint(latitude: latitude, longitude: longitude,
                                     accuracy: 5, date: date.addingTimeInterval(elapsed),
                                     elapsed: elapsed, segment: 0, phase: phase))
        }
        capture.points = points
        return [WorkoutRecord(date: date, title: "Walk & jog", seconds: 1200, distanceKM: 1.7, effort: .moderate, capture: capture),
                WorkoutRecord(date: Calendar.current.date(byAdding: .month, value: -1, to: date)!, title: "Easy walk", seconds: 900, effort: .light)]
    }
}
#endif
