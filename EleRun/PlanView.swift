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
                    Button("Edit run days & session time") { sheet = .schedule }.buttonStyle(SecondaryButtonStyle())
                    journal
                }.padding(20).padding(.bottom, 20)
            }.emberScreen().toolbar(.hidden, for: .navigationBar)
                .sheet(item: $sheet) { sheetContent($0) }
                .sheet(item: $selectedWorkout) { WorkoutEditor(record: $0, units: store.preferences.units).environment(\.emberNight, false) }
        }
    }
    private var schedule: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let first = dates.first, let last = dates.last {
                Text("\(first.formatted(.dateTime.month(.abbreviated).day())) – \(last.formatted(.dateTime.month(.abbreviated).day()))")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            }
            VStack(spacing: 0) {
                ForEach(dates, id: \.self) { date in
                    NavigationLink { PlanDayView(date: date, scheduled: isScheduled(date)) } label: { dayRow(date) }
                        .buttonStyle(.feedbackPlain)
                    if date != dates.last { Divider().padding(.horizontal, 16) }
                }
            }.clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
                .runCard(padding: 0)
        }
    }

    private func isScheduled(_ date: Date) -> Bool {
        !store.preferences.planPaused && store.runDays.contains(Calendar.current.component(.weekday, from: date))
    }
    private func dayRow(_ date: Date) -> some View {
        PlanScheduleRow(date: date, scheduled: isScheduled(date), plan: store.trainingPlan(at: date))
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
        case .workout: WorkoutFlowView().environment(\.emberNight, false)
        case .log:
            WorkoutEditor(record: WorkoutRecord(date: Date(), title: WorkoutKind.walkRun.rawValue, seconds: 1200, effort: .moderate),
                          units: store.preferences.units).environment(\.emberNight, false)
        }
    }
}

struct WorkoutJournalRow: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorScheme) private var scheme
    let workout: WorkoutRecord
    var subdued = false
    var greenBackground = false
    var body: some View {
        let ink: Color = scheme == .dark ? .black : .white
        let units = store.preferences.units
        let reading = WorkoutDistanceReading(kilometers: workout.completedDistanceKM, units: units)
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 16))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 16))
        layout {
            VStack(alignment: .leading, spacing: 8) {
                Text(WorkoutKind.displayName(workout.title)).font(.headline).lineLimit(2)
                Text(workout.date.formatted(.dateTime.month(.abbreviated).day().hour().minute()))
                    .font(.caption).foregroundStyle(.secondary)
                Text("\(WorkoutRecord.clock(workout.seconds)) min:sec")
                    .font(.subheadline.weight(.medium)).monospacedDigit()
                    .accessibilityLabel("Active time, \(WorkoutRecord.clock(workout.seconds)) minutes:seconds")
                if store.state.isDemo { Text("Sample journey").font(.caption).foregroundStyle(.secondary) }
                if let alternate = reading.alternate { Text(alternate).font(.caption).foregroundStyle(.secondary) }
                if let capture = workout.capture,
                   let elevation = WorkoutElevation(capture: capture).detail(units: units) {
                    Text(elevation).font(.caption).foregroundStyle(.secondary)
                        .accessibilityLabel("Estimated elevation: \(elevation)")
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
            HStack(alignment: .top, spacing: 12) {
                MetricTile(title: "Distance", value: reading.value, unit: reading.unit, compact: subdued, prominent: !subdued)
                    .frame(maxWidth: typeSize.isAccessibilitySize ? .infinity : subdued ? 96 : 120)
                Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary).padding(.top, 8)
            }
        }
        .foregroundStyle(greenBackground ? ink : Color.primary,
                         greenBackground ? ink.opacity(0.9) : Color.secondary)
        .runCard(subdued: subdued, fill: greenBackground ? RunStyle.positive(scheme) : nil)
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
                Text(scheduled ? WorkoutKind.displayName(store.trainingPlan(at: date).title) : "Rest day").font(.largeTitle.bold())
                if scheduled {
                    MetricTile(title: "Planned duration", value: "\(store.trainingPlan(at: date).minutes)", unit: "min").runCard()
                } else {
                    Text(date > .now && !Calendar.current.isDateInToday(date)
                         ? "No workout planned" : "No scheduled workout today.")
                        .foregroundStyle(.secondary)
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
        }.emberScreen()
            .navigationTitle(date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
            .navigationBarTitleDisplayMode(.inline).toolbar(.visible, for: .navigationBar)
            .sheet(isPresented: $workout) { WorkoutFlowView() }
    }
}
