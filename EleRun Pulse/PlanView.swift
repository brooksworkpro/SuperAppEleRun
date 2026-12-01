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
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    PageHeader(title: "Your next 7 days", subtitle: "\(scheduledCount) sessions, about \(scheduledCount * store.sessionMinutes) minutes. Your pace, your week.")
                    if store.state.isDemo { DemoBanner { sheet = .schedule } }
                    ForEach(dates, id: \.self) { date in
                        NavigationLink { PlanDayView(date: date, scheduled: isScheduled(date)) } label: { dayRow(date) }.buttonStyle(.plain)
                    }
                    Label("A gentle starting template based on your chosen days and session time. Adjust your schedule whenever life changes.", systemImage: "sparkles")
                        .font(.caption).foregroundStyle(.secondary).padding(.vertical, 12)
                    Button("Edit run days & session time") { sheet = .schedule }.font(.subheadline.weight(.semibold))
                    journal
                }.padding(20).padding(.bottom, 20)
            }.background(RunStyle.canvas(scheme)).toolbar(.hidden, for: .navigationBar)
                .sheet(item: $sheet) { sheetContent($0) }
                .sheet(item: $selectedWorkout) { WorkoutEditor(record: $0) }
        }
    }
    private func isScheduled(_ date: Date) -> Bool {
        !store.preferences.planPaused && store.runDays.contains(Calendar.current.component(.weekday, from: date))
    }
    private func dayRow(_ date: Date) -> some View {
        let scheduled = isScheduled(date)
        let today = Calendar.current.isDateInToday(date)
        return HStack(spacing: 16) {
            VStack(spacing: 4) {
                Text(date.formatted(.dateTime.weekday(.abbreviated)).uppercased()).font(.caption.bold()).foregroundStyle(today ? RunStyle.orange : .secondary)
                Text(date.formatted(.dateTime.day())).font(.title2.weight(.medium)).monospacedDigit()
            }.frame(width: 36)
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 6) {
                    Text(scheduled ? "Walk–run" : "Rest & recharge").font(.headline)
                    if today { Text("TODAY").font(.system(size: 9, weight: .bold)).tracking(1).foregroundStyle(.white).padding(5).background(RunStyle.orange, in: Capsule()) }
                }
                if scheduled {
                    IntervalStrip(kind: store.todaysKind, minutes: store.sessionMinutes)
                    Text("\(store.sessionMinutes) min · warm-up, intervals, cool-down").font(.caption2).foregroundStyle(.secondary)
                } else { Text("A little room for recovery.").font(.caption).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
        }.runCard().overlay(RoundedRectangle(cornerRadius: 28).strokeBorder(today ? RunStyle.orange.opacity(0.7) : .clear, lineWidth: 1.3))
    }
    private var journal: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                SectionHeading(title: "Recent runs")
                Button { sheet = .log } label: { Image(systemName: "plus.circle").font(.title2).frame(width: 44, height: 44) }.accessibilityLabel("Log a workout")
            }
            if store.workouts.isEmpty {
                Text("Your first run belongs here. Start on Today, or add a walk you've already done.")
                    .font(.subheadline).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading).runCard()
            }
            ForEach(store.workouts) { workout in
                Button { selectedWorkout = workout } label: { WorkoutJournalRow(workout: workout) }.buttonStyle(.plain)
            }
        }
    }
    @ViewBuilder private func sheetContent(_ target: PlanSheet) -> some View {
        switch target {
        case .schedule: ProfileEditor(startFresh: false)
        case .workout: WorkoutFlowView()
        case .log: WorkoutEditor(record: WorkoutRecord(date: Date(), title: "Walk–run", seconds: 1200, effort: .moderate))
        }
    }
}

struct WorkoutJournalRow: View {
    @Environment(EleRunStore.self) private var store
    let workout: WorkoutRecord
    var body: some View {
        HStack(spacing: 12) {
            IconBubble(symbol: workout.effort == .light ? "figure.walk" : "figure.run")
            VStack(alignment: .leading, spacing: 4) {
                Text(workout.title).font(.headline).lineLimit(1)
                Text(workout.date.formatted(.dateTime.month(.abbreviated).day())).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 4) {
                Text(workout.distanceKM.map { store.preferences.units.distance($0) } ?? WorkoutRecord.clock(workout.seconds)).font(.subheadline.weight(.semibold))
                Text("\(Int(workout.heartMinutes)) heart min").font(.caption).foregroundStyle(.secondary)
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
                Text(scheduled ? "A little movement.\nA stronger habit." : "Recovery is part\nof your rhythm.").font(.largeTitle.bold())
                Text(scheduled ? "\(store.sessionMinutes) minutes · gentle walk–run" : "No scheduled workout today.").foregroundStyle(.secondary)
                if scheduled {
                    IntervalStrip(kind: store.todaysKind, minutes: store.sessionMinutes)
                    ForEach(store.todaysKind.phases(minutes: store.sessionMinutes)) { phase in
                        HStack {
                            Text(phase.title).font(.subheadline)
                            Spacer()
                            Text(WorkoutRecord.clock(phase.seconds)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        }
                        Divider()
                    }
                }
                Text("Keep it conversational, and stop if you feel unwell. The plan is a starting template, not a fitness test or a medical prescription.")
                    .font(.subheadline).foregroundStyle(.secondary)
                PrimaryButton(title: "Open workout timer") { workout = true }
            }.padding(24)
        }.background(RunStyle.canvas(scheme))
            .navigationTitle(date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
            .navigationBarTitleDisplayMode(.inline).sheet(isPresented: $workout) { WorkoutFlowView() }
    }
}
