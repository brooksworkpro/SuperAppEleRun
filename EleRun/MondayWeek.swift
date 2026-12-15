import Foundation

/// The week EleRun shows and plans with: Monday to Sunday, whatever day the phone's calendar
/// starts its week on. The one helper for "this week": Today, the check-in, Progress, the
/// weekly 150, the interval planner and the first-week tip ask.
enum MondayWeek {
    static func containing(_ date: Date, calendar: Calendar = .current) -> DateInterval {
        let day = calendar.startOfDay(for: date)
        let sinceMonday = (calendar.component(.weekday, from: day) + 5) % 7
        let monday = calendar.date(byAdding: .day, value: -sinceMonday, to: day) ?? day
        let next = calendar.date(byAdding: .day, value: 7, to: monday) ?? monday.addingTimeInterval(7 * 86_400)
        return DateInterval(start: monday, end: next)
    }
}

/// Weeks for XP, levels, the Active Week medal and runner activity. Those are recalculated from
/// the whole history every time, so regrouping old weeks would take some away. Weeks before the
/// changeover keep the grouping they were earned with (the phone calendar's own week, Sunday to
/// Saturday in the US), the last one cut off the night before it; from the changeover on they
/// run Monday to Sunday.
struct RewardWeeks {
    /// The first Monday with Monday to Sunday reward weeks. It must be a Monday after the day
    /// the first build with it ships, and must never move once that build is out.
    static let changeoverDay = DateComponents(year: 2026, month: 12, day: 21)

    let calendar: Calendar
    let changeover: Date

    init(calendar: Calendar = .current) {
        self.calendar = calendar
        // The date is Gregorian even when the phone uses another calendar.
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        changeover = gregorian.date(from: Self.changeoverDay).map { calendar.startOfDay(for: $0) } ?? .distantFuture
    }

    /// The start of the reward week holding `date`.
    func start(of date: Date) -> Date {
        guard date < changeover else { return MondayWeek.containing(date, calendar: calendar).start }
        return calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? calendar.startOfDay(for: date)
    }

    /// True when `week` directly follows `previous` (both week starts). The week cut short by
    /// the changeover can be a single day, so missing it never breaks a run of weeks.
    func follows(_ week: Date, after previous: Date) -> Bool {
        guard let next = calendar.date(byAdding: .weekOfYear, value: 1, to: previous) else { return false }
        if next == week { return true }
        guard previous < changeover, week == changeover else { return false }
        // `previous` is the last whole week, or the short one itself.
        let short = calendar.dateInterval(of: .weekOfYear, for: changeover)?.start ?? changeover
        return previous == short || next == short
    }
}
