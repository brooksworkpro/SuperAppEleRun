import SwiftUI

struct FirstRunPlan: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    let back: () -> Void
    let finish: () -> Void
    @State private var days: Set<Int> = [2, 4, 6]
    @State private var minutes = 20
    @State private var kind = WorkoutKind.walkRun
    @State private var level = JogLevel.notYet
    @State private var loaded = false
    @State private var error: String?
    @AccessibilityFocusState private var errorFocused: Bool
    /// Already under their age, or at the bottom of the scale: nothing left to lower.
    private var keeps: Bool { (store.cardioComparison?.difference ?? 0) < 0 || (store.cardioAge ?? 75) <= 25 }
    private var nextDay: Date {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        return (0...6).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
            .first { days.contains(calendar.component(.weekday, from: $0)) } ?? today
    }
    private var preview: TrainingPlan {
        var state = store.state
        state.profile.runDays = days.sorted()
        state.profile.sessionMinutes = minutes
        var preferences = state.preferences ?? RunnerPreferences()
        preferences.preferredWorkout = kind
        preferences.startingJog = StartingJog(level: level, setAt: .now)
        state.preferences = preferences
        return TrainingEngine.plan(state: state, at: nextDay, kind: kind)
    }
    private var previewKey: String { "\(days.sorted())|\(minutes)|\(kind.rawValue)|\(level.rawValue)" }
    private var dayLabel: String {
        let calendar = Calendar.current
        if calendar.isDateInToday(nextDay) { return "Today · Your first session" }
        let date = nextDay.formatted(.dateTime.month(.abbreviated).day())
        if calendar.isDateInTomorrow(nextDay) { return "Tomorrow, \(date) · Your first session" }
        return "\(nextDay.formatted(.dateTime.weekday(.wide))), \(date) · Your first session"
    }
    var body: some View {
        FirstRunPage {
            VStack(alignment: .leading, spacing: 24) {
                HStack { FirstRunBackButton(action: back); Spacer() }
                FirstRunHeading(title: keeps ? "Your plan to keep it there" : "Your plan to lower it",
                                subtitle: "Pick days that fit your week. You can change anything later.")
                schedule
                choices
                ZStack(alignment: .topLeading) {
                    previewCard.id(previewKey).transition(.opacity)
                }.animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: previewKey)
                VStack(spacing: 0) { ReminderRows() }
                    .padding(.horizontal, 16).emberCard(padding: 0)
                Text("New to exercise, or have a heart condition? Check with your doctor first.")
                    .font(.footnote).foregroundStyle(RunStyle.tertiaryText)
                if let error { Text(error).foregroundStyle(.red).accessibilityFocused($errorFocused) }
            }
        } actions: {
            PrimaryButton(title: "Start my plan · \(days.count) \(days.count == 1 ? "day" : "days") a week", action: save)
                .disabled(days.isEmpty)
        }.onAppear(perform: load)
    }
    private var schedule: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Days").font(.headline)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 4) { dayButtons }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 4)], spacing: 10) { dayButtons }
            }
        }
    }
    @ViewBuilder private var dayButtons: some View {
        ForEach([2, 3, 4, 5, 6, 7, 1], id: \.self) { day in
            let selected = days.contains(day)
            Button {
                guard !selected || days.count > 1 else { return }
                Binding(get: { days.contains(day) }, set: { value in
                    if value { days.insert(day) } else { days.remove(day) }
                }).selectionFeedback(haptic: true).wrappedValue = !selected
            } label: {
                Text(Calendar.current.veryShortWeekdaySymbols[day - 1]).font(.footnote.weight(.semibold))
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .frame(width: 44, height: 44)
                    .foregroundStyle(selected ? RunStyle.actionLabel : RunStyle.primaryText)
                    .background(selected ? RunStyle.orange : RunStyle.surface, in: Circle())
                    .overlay(Circle().strokeBorder(selected ? .clear : RunStyle.border, lineWidth: 1))
                    .shadow(color: selected ? RunStyle.orange.opacity(0.3) : .clear, radius: 8)
            }.buttonStyle(.plain).accessibilityLabel(Calendar.current.weekdaySymbols[day - 1])
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityHint(selected && days.count == 1 ? "At least one day must stay selected." : "")
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.15), value: selected)
        }
    }
    private var choices: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Session length").font(.headline)
            if typeSize.isAccessibilitySize {
                ForEach([20, 30, 45, 60], id: \.self) { value in
                    FirstRunPill(title: "\(value) min", selected: minutes == value) { minutes = value }
                }
            } else {
                Picker("Session length", selection: $minutes) {
                    ForEach([20, 30, 45, 60], id: \.self) { Text("\($0) min").tag($0) }
                }.pickerStyle(.segmented).frame(minHeight: 44)
            }
            Text("Workout").font(.headline).padding(.top, 12)
            if typeSize.isAccessibilitySize {
                FirstRunPill(title: "Walk & jog", selected: kind == .walkRun) { kind = .walkRun }
                FirstRunPill(title: "Easy walk", selected: kind == .walk) { kind = .walk }
            } else {
                Picker("Workout", selection: $kind) {
                    Text("Walk & jog").tag(WorkoutKind.walkRun)
                    Text("Easy walk").tag(WorkoutKind.walk)
                }.pickerStyle(.segmented).frame(minHeight: 44)
            }
            Text("Right now, how long can you jog without stopping?").font(.headline).padding(.top, 12)
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 8) {
                ForEach(JogLevel.allCases) { option in
                    FirstRunPill(title: option.title, selected: level == option) { level = option }
                }
            }
        }
    }
    private var previewCard: some View {
        let plan = preview
        return VStack(alignment: .leading, spacing: 16) {
            Text(dayLabel).font(.footnote.weight(.semibold)).foregroundStyle(RunStyle.accentText)
            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
            layout {
                Text(plan.title).font(.title2.bold()).fixedSize(horizontal: false, vertical: true)
                if !typeSize.isAccessibilitySize { Spacer() }
                Text("\(plan.minutes) min").font(.subheadline).foregroundStyle(RunStyle.secondaryText)
            }
            IntervalBar(phases: plan.phases, height: 12)
            Text(TodayPhaseSummary.coloredText(plan.phases)).font(.footnote)
        }.emberCard(accentTop: true)
            .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(RunStyle.orange.opacity(0.35), lineWidth: 1))
    }
    private func load() {
        guard !loaded else { return }
        days = Set(store.runDays); minutes = store.sessionMinutes; kind = store.preferredWorkout
        level = store.preferences.startingJog?.level ?? .notYet
        loaded = true
    }
    private func save() {
        if store.saveFirstRunPlan(days: days.sorted(), minutes: minutes, kind: kind, level: level) { finish() }
        else { error = store.errorMessage ?? "Your plan couldn’t be saved. Please try again."; errorFocused = true }
    }
}
