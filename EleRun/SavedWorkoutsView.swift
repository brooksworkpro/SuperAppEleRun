import SwiftUI

/// The same saved-workout list used by Plan, also reachable from Today.
struct SavedWorkoutsList: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    let logWorkout: () -> Void
    let selectWorkout: (WorkoutRecord) -> Void

    var body: some View {
        let headerLayout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(spacing: 12))
        return VStack(alignment: .leading, spacing: 16) {
            headerLayout {
                SectionHeading(title: "Recent workouts")
                Button(action: logWorkout) {
                    Label("Log a workout", systemImage: "plus").font(.subheadline.weight(.semibold)).frame(minHeight: 44)
                }.accessibilityLabel("Log a workout")
            }
            if store.workouts.isEmpty {
                Text("No saved workouts. Start on Today or add a completed workout.")
                    .font(.subheadline).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading).runCard()
            }
            ForEach(store.workouts) { workout in
                Button { selectWorkout(workout) } label: { WorkoutJournalRow(workout: workout) }.buttonStyle(.feedbackPlain)
            }
        }
    }
}

struct SavedWorkoutsView: View {
    @Environment(EleRunStore.self) private var store
    @State private var selectedWorkout: WorkoutRecord?
    @State private var logWorkout = false

    var body: some View {
        ScrollView {
            SavedWorkoutsList(logWorkout: { logWorkout = true }, selectWorkout: { selectedWorkout = $0 })
                .padding(Space.x20)
        }.emberScreen().navigationTitle("Saved workouts").navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
            .sheet(item: $selectedWorkout) {
                WorkoutEditor(record: $0, units: store.preferences.units).environment(\.emberNight, false)
            }
            .sheet(isPresented: $logWorkout) {
                WorkoutEditor(record: WorkoutRecord(date: Date(), title: WorkoutKind.walkRun.rawValue, seconds: 1200, effort: .moderate),
                              units: store.preferences.units).environment(\.emberNight, false)
            }
    }
}
