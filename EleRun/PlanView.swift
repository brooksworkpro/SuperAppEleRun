import SwiftUI

private enum PlanSheet: String, Identifiable {
    case schedule, workout, log
    var id: String { rawValue }
}

struct PlanView: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.colorScheme) private var scheme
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
                VStack(alignment: .leading, spacing: 18) {
                    PageHeader(title: "Your next 7 days", subtitle: "\(scheduledCount) sessions, about \(plannedMinutes) minutes. Your pace, your week.")
                    if store.state.isDemo { DemoBanner { sheet = .schedule } }
                    ForEach(dates, id: \.self) { date in
                        NavigationLink { PlanDayView(date: date, scheduled: isScheduled(date)) } label: { dayRow(date) }.buttonStyle(.feedbackPlain)
                    }
                    Label("Each session adapts to your saved workouts and check-ins. Upcoming previews update after you save; missed sessions are never added as catch-up workouts.", systemImage: "sparkles")
                        .font(.caption).foregroundStyle(.secondary).padding(.vertical, 12)
                    Button("Edit run days & session time") { sheet = .schedule }.font(.subheadline.weight(.semibold))
                    journal
                }.padding(20).padding(.bottom, 20)
            }.background(RunStyle.canvas(scheme)).toolbar(.hidden, for: .navigationBar)
                .sheet(item: $sheet) { sheetContent($0) }
                .sheet(item: $selectedWorkout) { WorkoutEditor(record: $0, units: store.preferences.units) }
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
            VStack(spacing: 4) {
                Text(date.formatted(.dateTime.weekday(.abbreviated)).uppercased()).font(.caption.bold()).foregroundStyle(today ? RunStyle.orange : .secondary)
                Text(date.formatted(.dateTime.day())).font(.title2.weight(.medium)).monospacedDigit()
            }.frame(width: 36)
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 6) {
                    Text(scheduled ? "Planned workout" : "Rest day").font(.headline)
                    if today { Text("TODAY").font(.system(size: 9, weight: .bold)).tracking(1).foregroundStyle(.white).padding(5).background(RunStyle.orange, in: Capsule()) }
                }
                if scheduled {
                    PlanTimeline(phases: plan.phases)
                    Text("\(plan.minutes) min · \(plan.title)").font(.caption2).foregroundStyle(.secondary)
                    Text(plan.reason).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                } else { Text("A little room for recovery.").font(.caption).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
        }.runCard().overlay(RoundedRectangle(cornerRadius: 28).strokeBorder(today ? RunStyle.orange.opacity(0.7) : .clear, lineWidth: 1.3))
    }
    private var journal: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                SectionHeading(title: "Recent workouts")
                Button { sheet = .log } label: { Image(systemName: "plus.circle").font(.title2).frame(width: 44, height: 44) }.accessibilityLabel("Log a workout")
            }
            if store.workouts.isEmpty {
                Text("No workouts saved yet. Start one on Today, or add a walk or run you have already completed.")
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
    let workout: WorkoutRecord
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                IconBubble(symbol: workout.effort == .light ? "figure.walk" : "figure.run")
                VStack(alignment: .leading, spacing: 4) {
                    Text(workout.title).font(.headline).lineLimit(2)
                    Text(workout.date.formatted(.dateTime.month(.abbreviated).day()))
                        .font(.caption).foregroundStyle(.secondary)
                    if store.state.isDemo {
                        Text("Sample journey").font(.caption2).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 4)
                Text(WorkoutRecord.clock(workout.seconds)).font(.subheadline.monospacedDigit())
            }
            CompletedWorkoutCardDetails(workout: workout, units: store.preferences.units, includesClimbingSummary: false)
            if let capture = workout.capture,
               let elevation = WorkoutElevation(capture: capture).detail(units: store.preferences.units) {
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
            VStack(alignment: .leading, spacing: 22) {
                IconBubble(symbol: scheduled ? "figure.run" : "leaf")
                Text(scheduled ? "Planned workout" : "Rest day").font(.largeTitle.bold())
                Text(scheduled ? "\(store.trainingPlan(at: date).minutes) minutes · \(store.trainingPlan(at: date).title)" : "No scheduled workout today.").foregroundStyle(.secondary)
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
                Text("Keep it conversational, and stop if you feel unwell. Your plan adapts after saved workouts and check-ins; it is not a fitness test or a medical prescription.")
                    .font(.subheadline).foregroundStyle(.secondary)
                PrimaryButton(title: "Open workout timer") { workout = true }
            }.padding(24)
        }.background(RunStyle.canvas(scheme))
            .navigationTitle(date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
            .navigationBarTitleDisplayMode(.inline).sheet(isPresented: $workout) { WorkoutFlowView() }
    }
}
