import SwiftUI

private enum PlanSheet: String, Identifiable {
    case schedule, workout, log
    var id: String { rawValue }
}

struct PlanView: View {
    @Environment(EleRunStore.self) private var store
    @Environment(FirstRunPresentation.self) private var firstRun
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var sheet: PlanSheet?
    @State private var selectedWorkout: WorkoutRecord?
    private var dates: [Date] {
        (0..<7).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: Calendar.current.startOfDay(for: Date())) }
    }
    private var scheduledCount: Int { dates.filter { isScheduled($0) }.count }
    private var plannedMinutes: Int {
        dates.filter { isScheduled($0) }.reduce(0) { $0 + plan(on: $1).minutes }
    }
    private func plan(on date: Date) -> TrainingPlan {
        store.state.finishedPlan(on: date) ?? store.trainingPlan(at: date)
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    header
                    if store.state.isDemo { DemoBanner { firstRun.present(.about, store: store) } }
                    if !typeSize.isAccessibilitySize {
                        ViewThatFits(in: .horizontal) {
                            weekStrip.frame(minWidth: 7 * 44 + 16)
                            EmptyView()
                        }
                    }
                    schedule
                    scheduleFooter
                    SavedWorkoutsList(logWorkout: { sheet = .log }, selectWorkout: { selectedWorkout = $0 })
                }.padding(20).padding(.bottom, 20)
                    .background(alignment: .top) { AmbientGlow() }
            }.emberScreen().toolbar(.hidden, for: .navigationBar)
                .sheet(item: $sheet) { sheetContent($0) }
                .sheet(item: $selectedWorkout) { WorkoutSummarySheet(workoutID: $0.id) }
        }
    }
    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Plan").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
            if scheduledCount == 0 {
                Text("No sessions in the next 7 days").foregroundStyle(RunStyle.secondaryText)
            } else {
                Text(sessionCount + AttributedString(" · about \(plannedMinutes) minutes in the next 7 days"))
                    .foregroundStyle(RunStyle.secondaryText)
            }
            Label(store.cardioOutlook.summary, systemImage: "heart").foregroundStyle(RunStyle.primaryText)
                .accessibilityIdentifier("plan.phase")
            if store.preferences.planPaused { pausedLine }
        }.font(.subheadline)
    }
    private var sessionCount: AttributedString {
        var value = AttributedString("\(scheduledCount) \(scheduledCount == 1 ? "session" : "sessions")")
        value.foregroundColor = RunStyle.primaryText
        value.font = .subheadline.weight(.semibold)
        return value
    }
    private var pausedLine: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { pausedText; resumeButton }
            VStack(alignment: .leading, spacing: 4) { pausedText; resumeButton }
        }
    }
    private var pausedText: some View {
        Text("Plan paused. Scheduled days are rest days.").foregroundStyle(RunStyle.secondaryText)
    }
    private var resumeButton: some View {
        Button {
            var preferences = store.preferences
            preferences.planPaused = false
            store.setPreferences(preferences)
        } label: { Text("Resume").minimumTapTarget() }
        .font(.subheadline.weight(.semibold)).foregroundStyle(RunStyle.accentText).frame(minHeight: 44)
    }
    private var weekStrip: some View {
        HStack(spacing: 0) {
            ForEach(dates, id: \.self) { date in
                NavigationLink {
                    PlanDayView(date: date, scheduled: isScheduled(date))
                } label: {
                    PlanWeekDay(date: date, scheduled: isScheduled(date))
                        .contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }.padding(.horizontal, 8).padding(.vertical, 14)
            .background(RunStyle.surface, in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(RunStyle.border, lineWidth: 1))
    }
    private var schedule: some View {
        VStack(spacing: 12) {
            ForEach(dates, id: \.self) { date in
                NavigationLink {
                    PlanDayView(date: date, scheduled: isScheduled(date))
                } label: {
                    PlanScheduleRow(date: date, scheduled: isScheduled(date), plan: plan(on: date),
                                    doneToday: Calendar.current.isDateInToday(date) && store.workouts.contains { Calendar.current.isDateInToday($0.date) })
                }.buttonStyle(.feedbackPlain)
            }
        }
    }
    private var scheduleFooter: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label {
                Text("Plans update after saved workouts and check-ins.").foregroundStyle(RunStyle.secondaryText)
            } icon: {
                Image(systemName: "sparkles").foregroundStyle(RunStyle.warmUpText).accessibilityHidden(true)
            }.font(.footnote)
            Button("Edit run days & session time") { sheet = .schedule }.buttonStyle(SecondaryButtonStyle())
        }
    }
    private func isScheduled(_ date: Date) -> Bool {
        !store.preferences.planPaused && store.runDays.contains(Calendar.current.component(.weekday, from: date))
    }
    @ViewBuilder private func sheetContent(_ target: PlanSheet) -> some View {
        switch target {
        case .schedule: ProfileEditor(startFresh: false)
        case .workout: WorkoutFlowView()
        case .log:
            WorkoutEditor(record: WorkoutRecord(date: Date(), title: WorkoutKind.walkRun.rawValue, seconds: 1200, effort: .moderate),
                          units: store.preferences.units)
        }
    }
}

private struct PlanWeekDay: View {
    let date: Date
    let scheduled: Bool
    private var today: Bool { Calendar.current.isDateInToday(date) }
    var body: some View {
        VStack(spacing: 8) {
            Text(date.formatted(.dateTime.weekday(.narrow)))
                .font(.caption.weight(.semibold)).foregroundStyle(RunStyle.tertiaryText)
            Text(date.formatted(.dateTime.day())).font(.subheadline.weight(.semibold))
                .foregroundStyle(today ? Color(hex: 0x0B0B0C) : scheduled ? RunStyle.primaryText : RunStyle.secondaryText)
                .frame(width: 36, height: 36)
                .background(today ? RunStyle.primaryText : scheduled ? RunStyle.orange.opacity(0.14) : .clear, in: Circle())
                .overlay(Circle().strokeBorder(scheduled && !today ? RunStyle.accentText.opacity(0.75) : .clear, lineWidth: 1.5))
            Circle().fill(scheduled ? RunStyle.orange : .clear).frame(width: 5, height: 5)
        }.frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(date.formatted(.dateTime.weekday(.wide).day())), \(scheduled ? "session" : "rest day")\(today ? ", today" : "")")
    }
}

extension SavedState {
    /// What was planned for the latest session finished that day. The plan moves on as soon as a
    /// workout is saved, so a finished day keeps its own.
    func finishedPlan(on date: Date, calendar: Calendar = .current) -> TrainingPlan? {
        workouts.filter { calendar.isDate($0.date, inSameDayAs: date) && $0.training?.plan != nil }
            .max { $0.date < $1.date }?.training?.plan
    }
}
