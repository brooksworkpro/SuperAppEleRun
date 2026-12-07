import SwiftUI

/// The recent preview uses the same rows as the complete monthly history.
struct SavedWorkoutsList: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    let logWorkout: () -> Void
    let selectWorkout: (WorkoutRecord) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            SavedWorkoutCard(workouts: Array(store.workouts.prefix(3)), selectWorkout: selectWorkout)
            LogWorkoutButton(action: logWorkout)
        }
    }
    private var header: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
        return layout {
            Text("Recent workouts").font(.title2.bold()).foregroundStyle(RunStyle.primaryText)
                .frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
            NavigationLink { SavedWorkoutsView() } label: {
                Text("See all").font(.subheadline.weight(.semibold)).foregroundStyle(RunStyle.accentText).frame(minHeight: 44)
            }.buttonStyle(.feedbackPlain).accessibilityLabel("See all saved workouts")
        }
    }
}

struct SavedWorkoutsView: View {
    @Environment(EleRunStore.self) private var store
    @State private var selectedWorkout: WorkoutRecord?
    @State private var logWorkout = false
    private var months: [WorkoutMonth] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: store.workouts) { calendar.dateInterval(of: .month, for: $0.date)?.start ?? calendar.startOfDay(for: $0.date) }
        return grouped.keys.sorted(by: >).map { WorkoutMonth(id: $0, workouts: grouped[$0] ?? []) }
    }
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 24) {
                if store.workouts.isEmpty { SavedWorkoutCard(workouts: [], selectWorkout: { selectedWorkout = $0 }) }
                ForEach(months) { month in
                    VStack(alignment: .leading, spacing: 12) {
                        Text(month.id.formatted(.dateTime.month(.wide).year())).font(.title2.bold())
                            .foregroundStyle(RunStyle.primaryText).accessibilityAddTraits(.isHeader)
                        SavedWorkoutCard(workouts: month.workouts, selectWorkout: { selectedWorkout = $0 })
                    }
                }
                LogWorkoutButton { logWorkout = true }
            }.padding(20)
        }.emberScreen().navigationTitle("Saved workouts").navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
            .sheet(item: $selectedWorkout) { WorkoutSummarySheet(workoutID: $0.id) }
            .sheet(isPresented: $logWorkout) {
                WorkoutEditor(record: WorkoutRecord(date: Date(), title: WorkoutKind.walkRun.rawValue, seconds: 1200, effort: .moderate),
                              units: store.preferences.units)
            }
    }
}

private struct WorkoutMonth: Identifiable {
    let id: Date
    let workouts: [WorkoutRecord]
}

struct SavedWorkoutCard: View {
    let workouts: [WorkoutRecord]
    let selectWorkout: (WorkoutRecord) -> Void
    var body: some View {
        VStack(spacing: 0) {
            if workouts.isEmpty {
                Text("No saved workouts yet. Start one on Today, or log one you've done.")
                    .font(.subheadline).foregroundStyle(RunStyle.secondaryText)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(16)
            }
            ForEach(workouts) { workout in
                Button { selectWorkout(workout) } label: { SavedWorkoutRow(workout: workout) }.buttonStyle(.feedbackPlain)
                if workout.id != workouts.last?.id { Rectangle().fill(RunStyle.border).frame(height: 0.5).padding(.horizontal, 16) }
            }
        }.background(RunStyle.surface, in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(RunStyle.border, lineWidth: 1))
    }
}

private struct SavedWorkoutRow: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    let workout: WorkoutRecord
    private var units: RunUnits { store.preferences.units }
    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            TodayRouteThumbnail(workout: workout, size: 56)
            VStack(alignment: .leading, spacing: 4) {
                Text(WorkoutKind.displayName(workout.title)).font(.headline).foregroundStyle(RunStyle.primaryText)
                Text("\(workout.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())) · \(WorkoutRecord.clock(workout.seconds))")
                    .font(.footnote).foregroundStyle(RunStyle.secondaryText)
            }.frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 10) {
                readings
                Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                    .foregroundStyle(RunStyle.tertiaryText).accessibilityHidden(true)
            }
        }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
    }
    private var readings: some View {
        VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing, spacing: 4) {
            Text(TodayWorkoutReading.distance(workout.completedDistanceKM, units: units))
                .font(.headline).foregroundStyle(RunStyle.primaryText)
            if workout.completedDistanceKM != nil {
                Text(TodayWorkoutReading.pace(workout, units: units)).font(.footnote).foregroundStyle(RunStyle.secondaryText)
            }
        }.fixedSize(horizontal: !typeSize.isAccessibilitySize, vertical: false)
    }
}

private struct LogWorkoutButton: View {
    let action: () -> Void
    var body: some View {
        Button("Log a workout", action: action).font(.subheadline.weight(.semibold))
            .foregroundStyle(RunStyle.accentText).frame(maxWidth: .infinity, minHeight: 44).buttonStyle(.feedbackPlain)
    }
}
