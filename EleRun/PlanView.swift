import SwiftUI

private enum PlanSheet: String, Identifiable {
    case schedule, workout, log
    var id: String { rawValue }
}

struct PlanView: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var sheet: PlanSheet?
    @State private var selectedWorkout: WorkoutRecord?
    private var dates: [Date] {
        (0..<7).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: Calendar.current.startOfDay(for: Date())) }
    }
    private var scheduledCount: Int { dates.filter { isScheduled($0) }.count }
    private var plannedMinutes: Int {
        dates.filter { isScheduled($0) }.reduce(0) { $0 + store.trainingPlan(at: $1).minutes }
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: RunStyle.sectionSpacing) {
                    PageHeader(title: "Your next 7 days", subtitle: "\(scheduledCount) sessions · about \(plannedMinutes) minutes.")
                    if store.state.isDemo { DemoBanner { sheet = .schedule } }
                    schedule
                    Label("Plans update after saved workouts and check-ins.", systemImage: "sparkles")
                        .font(.caption).foregroundStyle(.secondary).padding(.vertical, 12)
                    Button("Edit run days & session time") { sheet = .schedule }.font(.subheadline.weight(.semibold))
                    journal
                }.padding(20).padding(.bottom, 20)
            }.background(RunStyle.canvas(scheme)).toolbar(.hidden, for: .navigationBar)
                .sheet(item: $sheet) { sheetContent($0) }
                .sheet(item: $selectedWorkout) { WorkoutEditor(record: $0, units: store.preferences.units) }
        }
    }
    private var schedule: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let first = dates.first, let last = dates.last {
                Text("\(first.formatted(.dateTime.month(.abbreviated).day())) – \(last.formatted(.dateTime.month(.abbreviated).day()))")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            }
            ForEach(dates, id: \.self) { date in
                NavigationLink { PlanDayView(date: date, scheduled: isScheduled(date)) } label: { dayRow(date) }
                    .buttonStyle(.feedbackPlain)
            }
        }
    }

    private func isScheduled(_ date: Date) -> Bool {
        !store.preferences.planPaused && store.runDays.contains(Calendar.current.component(.weekday, from: date))
    }
    private func dayRow(_ date: Date) -> some View {
        let scheduled = isScheduled(date)
        let today = Calendar.current.isDateInToday(date)
        let plan = store.trainingPlan(at: date)
        return HStack(spacing: 16) {
            VStack(spacing: 6) {
                Text(date.formatted(.dateTime.weekday(.abbreviated))).font(.caption.weight(.semibold))
                Text(date.formatted(.dateTime.day())).font(.title2.bold()).monospacedDigit()
            }.foregroundStyle(today ? RunStyle.orange : .primary)
                .frame(width: 48, height: 64)
                .background(today ? RunStyle.orange.opacity(0.1) : RunStyle.raised(scheme), in: RoundedRectangle(cornerRadius: 14))
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Text(scheduled ? plan.title : "Rest day").font(.headline)
                    if today { Text("TODAY").font(.caption2.weight(.bold)).foregroundStyle(RunStyle.orange) }
                }
                if scheduled {
                    Text("\(plan.minutes) min").font(.title3.weight(.semibold)).monospacedDigit()
                    PlanTimeline(phases: plan.phases)
                    Text(plan.reason).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
        }.runCard().overlay(RoundedRectangle(cornerRadius: RunStyle.cornerRadius).strokeBorder(today ? RunStyle.orange.opacity(0.7) : .clear, lineWidth: 1.3))
    }
    private var journal: some View {
        let headerLayout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(spacing: 12))
        return VStack(alignment: .leading, spacing: 16) {
            headerLayout {
                SectionHeading(title: "Recent workouts")
                Button { sheet = .log } label: {
                    Label("Log a workout", systemImage: "plus").font(.subheadline.weight(.semibold)).frame(minHeight: 44)
                }.accessibilityLabel("Log a workout")
            }
            if store.workouts.isEmpty {
                Text("No saved workouts. Start on Today or add a completed workout.")
                    .font(.subheadline).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading).runCard()
            }
            ForEach(store.workouts) { workout in
                Button { selectedWorkout = workout } label: { WorkoutJournalRow(workout: workout) }.buttonStyle(.feedbackPlain)
            }
        }
    }
    @ViewBuilder private func sheetContent(_ target: PlanSheet) -> some View {
        switch target {
        case .schedule: ProfileEditor(startFresh: false)
        case .workout: WorkoutFlowView()
        case .log:
            WorkoutEditor(record: WorkoutRecord(date: Date(), title: "Walk–run", seconds: 1200, effort: .moderate),
                          units: store.preferences.units)
        }
    }
}

struct WorkoutJournalRow: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    let workout: WorkoutRecord
    var body: some View {
        let units = store.preferences.units
        let reading = WorkoutDistanceReading(kilometers: workout.completedDistanceKM, units: units)
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 16))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 16))
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(workout.title).font(.headline).lineLimit(2)
                    Text(workout.date.formatted(.dateTime.month(.abbreviated).day().hour().minute()))
                        .font(.caption).foregroundStyle(.secondary)
                    if store.state.isDemo { Text("Sample journey").font(.caption).foregroundStyle(.secondary) }
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
            }
            layout {
                MetricTile(title: "Distance", value: reading.value, unit: reading.unit, compact: true)
                MetricTile(title: "Active time", value: WorkoutRecord.clock(workout.seconds), unit: "min:sec", compact: true)
            }
            if let alternate = reading.alternate { Text(alternate).font(.caption).foregroundStyle(.secondary) }
            if let capture = workout.capture,
               let elevation = WorkoutElevation(capture: capture).detail(units: units) {
                Text(elevation).font(.caption).foregroundStyle(.secondary)
                    .accessibilityLabel("Estimated elevation: \(elevation)")
            }
        }.runCard()
    }
}

struct PlanDayView: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    let date: Date
    let scheduled: Bool
    @State private var workout = false
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: RunStyle.sectionSpacing) {
                Text(scheduled ? store.trainingPlan(at: date).title : "Rest day").font(.largeTitle.bold())
                if scheduled {
                    MetricTile(title: "Planned duration", value: "\(store.trainingPlan(at: date).minutes)", unit: "min").runCard()
                } else {
                    Text("No scheduled workout today.").foregroundStyle(.secondary)
                }
                if scheduled {
                    Text(store.trainingPlan(at: date).reason).font(.subheadline)
                    PlanTimeline(phases: store.trainingPlan(at: date).phases)
                    ForEach(store.trainingPlan(at: date).phases) { phase in
                        HStack {
                            Text(phase.title).font(.subheadline)
                            Spacer()
                            Text(WorkoutRecord.clock(phase.seconds)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        }
                        Divider()
                    }
                }
                Text("Keep a conversational pace.")
                    .font(.subheadline).foregroundStyle(.secondary)
                PrimaryButton(title: "Open workout timer") { workout = true }
            }.padding(24)
        }.background(RunStyle.canvas(scheme))
            .navigationTitle(date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
            .navigationBarTitleDisplayMode(.inline).toolbar(.visible, for: .navigationBar)
            .sheet(isPresented: $workout) { WorkoutFlowView() }
    }
}
