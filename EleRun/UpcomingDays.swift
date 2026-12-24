import Foundation

/// One planned day ahead, named and timed the way the Plan tab shows it.
struct UpcomingDay: Equatable, Sendable {
    /// Local midnight of the day.
    var date: Date
    var name: String
    var minutes: Int
    /// The first planned day on or after a fitness check's due date.
    var checkDue: Bool
}

/// The planned days ahead, in one place for reminders and the Home Screen widget.
enum UpcomingDays {
    /// Today and the 27 days after it.
    static let length = 28

    /// Why there's no session ahead, or nil when the plan runs as scheduled.
    enum Stop: Equatable, Sendable { case sample, safetyHold, paused }

    static func stop(_ state: SavedState, now: Date = .now) -> Stop? {
        if state.isDemo { return .sample }
        if TrainingEngine.hasWarningSymptoms(state: state, at: now) { return .safetyHold }
        return state.preferences?.planPaused == true ? .paused : nil
    }

    /// Run days for the next 4 weeks. Empty while the plan is stopped; today is left out once
    /// its workout has started or is saved.
    static func list(_ state: SavedState, cardio: CardioStatus? = nil, nextCheck: Date? = nil, limit: Int = length,
                     before end: Date? = nil, now: Date = .now, calendar: Calendar = .current) -> [UpcomingDay] {
        guard stop(state, now: now) == nil else { return [] }
        let today = calendar.startOfDay(for: now)
        let runDays = Set(state.profile.runDays ?? [2, 4, 6])
        let begun = state.activeSession != nil || state.workouts.contains { calendar.isDate($0.date, inSameDayAs: now) }
        let checkDay = nextCheck.flatMap { firstRunDay(onOrAfter: $0, runDays: runDays, calendar: calendar) }
        return Array((0..<length).lazy.compactMap { offset -> UpcomingDay? in
            guard let day = calendar.date(byAdding: .day, value: offset, to: today),
                  end.map({ day < $0 }) ?? true,
                  runDays.contains(calendar.component(.weekday, from: day)),
                  !(offset == 0 && begun) else { return nil }
            let plan = TrainingEngine.plan(state: state, at: day, cardio: cardio)
            return UpcomingDay(date: day, name: WorkoutKind.displayName(plan.title), minutes: plan.minutes,
                               checkDue: day == checkDay)
        }.prefix(limit))
    }

    private static func firstRunDay(onOrAfter date: Date, runDays: Set<Int>, calendar: Calendar) -> Date? {
        let first = calendar.startOfDay(for: date)
        return (0..<7).lazy.compactMap { calendar.date(byAdding: .day, value: $0, to: first) }
            .first { runDays.contains(calendar.component(.weekday, from: $0)) }
    }
}

extension EleRunStore {
    /// Up to where the subscription reaches.
    var upcomingDays: [UpcomingDay] {
        UpcomingDays.list(state, cardio: cardioStatus, nextCheck: nextCheck, before: SubscriptionStore.shared.planEnds)
    }
    /// The next planned session, for a rest day. Nil while the plan is paused or stopped.
    var nextSession: UpcomingDay? { UpcomingDays.list(state, cardio: cardioStatus, limit: 1).first }

    /// The one place that brings reminders and the widget in line with the plan: at launch, on
    /// return to the app, on a new day and whenever the saved data or the workout in progress
    /// changes. Saved data that can't be read leaves both as they were.
    func refreshUpcoming() {
        guard canSaveJournal else { return }
        let days = upcomingDays
        reminders.rebuild(for: days)
        widgetFile.update(widgetSnapshot(days, before: SubscriptionStore.shared.planEnds))
    }
}
