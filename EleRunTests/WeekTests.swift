import Foundation
import Testing
@testable import EleRun

/// One week everywhere, Monday to Sunday, and XP, levels and medals that never change for
/// weeks before the changeover. In memory only.
@MainActor
@Suite("Weeks")
enum WeekTests {
    /// The phone calendar's first weekday: Sunday in the US, Monday in most of Europe.
    nonisolated static let firstWeekdays = [1, 2]

    private static func calendar(firstWeekday: Int, zone: String = "America/New_York") -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US")
        calendar.timeZone = TimeZone(identifier: zone)!
        calendar.firstWeekday = firstWeekday
        return calendar
    }
    private static func date(_ month: Int, _ day: Int, _ hour: Int = 12, _ minute: Int = 0, year: Int = 2026,
                             in calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    // MARK: This week

    @Test(arguments: firstWeekdays)
    static func everyDayBelongsToItsMondayWeek(firstWeekday: Int) {
        let calendar = calendar(firstWeekday: firstWeekday)
        let monday = date(12, 14, 0, in: calendar), next = date(12, 21, 0, in: calendar)
        for day in 14...20 {
            for (hour, minute) in [(0, 0), (12, 0), (23, 59)] {
                let week = MondayWeek.containing(date(12, day, hour, minute, in: calendar), calendar: calendar)
                #expect(week == DateInterval(start: monday, end: next), "December \(day), \(hour):\(minute)")
            }
        }
        #expect(MondayWeek.containing(date(12, 13, 23, 59, in: calendar), calendar: calendar).end == monday, "Sunday ends the week before")
        #expect(MondayWeek.containing(next, calendar: calendar).start == next, "Monday starts the next one")
    }

    /// The week clocks change is an hour longer or shorter and still runs midnight to midnight.
    @Test(arguments: firstWeekdays)
    static func clockChangeWeeks(firstWeekday: Int) {
        let calendar = calendar(firstWeekday: firstWeekday)
        for (month, sunday, hours) in [(3, 8, 167.0), (11, 1, 169.0)] {
            let late = date(month, sunday, 23, 30, in: calendar)
            let week = MondayWeek.containing(late, calendar: calendar)
            #expect(week.duration == hours * 3600, "\(month)/\(sunday)")
            #expect(calendar.component(.weekday, from: week.start) == 2 && calendar.component(.hour, from: week.start) == 0)
            #expect(calendar.component(.weekday, from: week.end) == 2 && calendar.component(.hour, from: week.end) == 0)
            let after = MondayWeek.containing(date(month, sunday + 1, 0, 30, in: calendar), calendar: calendar)
            #expect(after.start == week.end, "Monday morning is the next week")
            // XP weeks before the changeover handle the same weeks as they always have.
            let weeks = RewardWeeks(calendar: calendar)
            #expect(weeks.start(of: late) == calendar.dateInterval(of: .weekOfYear, for: late)?.start)
        }
    }

    /// Today's bars, the check-in and Progress read the same interval.
    @Test static func storeUsesOneWeek() {
        let store = EleRunStore.shared
        let week = MondayWeek.containing(.now)
        #expect(store.weekInterval == week)
        #expect(store.weekActivityDays.count == 7 && store.weekActivityDays.first == week.start)
        #expect(store.weekActivityDays.allSatisfy { $0 >= week.start && $0 < week.end })
        #expect(Calendar.current.component(.weekday, from: week.start) == 2)
    }

    /// A check-in on Sunday belongs to the week that began on Monday, and the next Monday asks
    /// again. Saving replaces only the check-in with the same ID.
    @Test static func checkInsKeepTheirWeekAndEachOther() {
        let calendar = calendar(firstWeekday: 1)
        var state = SavedState(profile: .sample)
        let sundayBefore = checkIn(date(12, 13, in: calendar)), tuesday = checkIn(date(12, 15, in: calendar))
        var sunday = checkIn(date(12, 20, 9, in: calendar))
        for item in [sundayBefore, tuesday, sunday] { state.saveCheckIn(item) }
        #expect(state.checkIns == [sundayBefore, tuesday, sunday], "Two in one week both stay")
        let onSunday = MondayWeek.containing(date(12, 20, 20, in: calendar), calendar: calendar)
        #expect(state.latestCheckIn(in: onSunday) == sunday, "The latest one this week opens for editing")
        sunday.energy = 5
        state.saveCheckIn(sunday)
        #expect(state.checkIns == [sundayBefore, tuesday, sunday], "The same ID is replaced")
        let onMonday = MondayWeek.containing(date(12, 21, 0, in: calendar), calendar: calendar)
        #expect(state.latestCheckIn(in: onMonday) == nil, "Monday asks for a new check-in")
        state.checkIns.removeAll { $0.id == sunday.id }
        #expect(state.latestCheckIn(in: onSunday) == tuesday, "Tuesday's check-in still counts on Sunday")
    }

    // MARK: Reward weeks and the changeover

    @Test static func changeoverIsAMonday() {
        for zone in ["America/New_York", "Pacific/Auckland", "Asia/Kolkata", "America/Santiago"] {
            let calendar = calendar(firstWeekday: 1, zone: zone)
            let weeks = RewardWeeks(calendar: calendar)
            #expect(calendar.component(.weekday, from: weeks.changeover) == 2, "\(zone)")
            #expect(weeks.changeover == calendar.startOfDay(for: weeks.changeover), "\(zone)")
        }
        // A phone set to another calendar changes over on the same day.
        var buddhist = Calendar(identifier: .buddhist)
        buddhist.timeZone = TimeZone(identifier: "Asia/Bangkok")!
        #expect(RewardWeeks(calendar: buddhist).changeover == RewardWeeks(calendar: calendar(firstWeekday: 1, zone: "Asia/Bangkok")).changeover)
    }

    /// The first date with Monday to Sunday reward weeks, `days` after it.
    private static func changeover(plus days: Int, hour: Int = 12, in calendar: Calendar) -> Date {
        let start = RewardWeeks(calendar: calendar).changeover
        return calendar.date(byAdding: DateComponents(day: days, hour: hour), to: start)!
    }

    @Test static func sundayCalendarsCutTheLastOldWeekShort() {
        let calendar = calendar(firstWeekday: 1)
        let weeks = RewardWeeks(calendar: calendar)
        func start(_ days: Int) -> Date { weeks.start(of: changeover(plus: days, in: calendar)) }
        let midnight: (Int) -> Date = { changeover(plus: $0, hour: 0, in: calendar) }
        // The Sunday before the changeover is a week of its own; Monday starts the new weeks.
        #expect((-8...(-2)).allSatisfy { start($0) == midnight(-8) }, "Sunday to Saturday, as before")
        #expect(start(-1) == midnight(-1), "The last old week is cut off the night before")
        #expect((0...6).allSatisfy { start($0) == midnight(0) }, "Monday to Sunday")
        #expect((7...13).allSatisfy { start($0) == midnight(7) }, "And every week after")
        #expect(weeks.start(of: weeks.changeover) == weeks.changeover)
        #expect(weeks.start(of: weeks.changeover.addingTimeInterval(-1)) == midnight(-1))
    }

    @Test static func mondayCalendarsNeverChange() {
        let calendar = calendar(firstWeekday: 2)
        let weeks = RewardWeeks(calendar: calendar)
        for days in -400...400 {
            let date = changeover(plus: days, in: calendar)
            #expect(weeks.start(of: date) == MondayWeek.containing(date, calendar: calendar).start, "\(days) days")
        }
    }

    /// Two run days a week keep one unbroken run of weeks across the changeover; a missed
    /// whole week still ends it.
    @Test(arguments: firstWeekdays)
    static func runOfWeeksCrossesTheChangeover(firstWeekday: Int) {
        let calendar = calendar(firstWeekday: firstWeekday)
        func streak(_ days: [Int]) -> Int {
            RunnerActivity(workouts: days.map { workout(changeover(plus: $0, in: calendar)) },
                           now: changeover(plus: 60, in: calendar), calendar: calendar)[.streak]
        }
        // Tuesday and Thursday, three weeks before and three after.
        #expect(streak([-20, -18, -13, -11, -6, -4, 1, 3, 8, 10, 15, 17]) == 6)
        #expect(streak([-20, -18, -13, -11, 1, 3, 8, 10]) == 2, "The week before the changeover was missed")
        #expect(streak([-6, -4, 8, 10]) == 1, "The week after the changeover was missed")
    }

    // MARK: What people earned stays

    nonisolated static let histories = (1...40).flatMap { seed in firstWeekdays.map { [seed, $0] } }

    /// A generated year before the changeover: XP, level, level dates, the runner's numbers and
    /// every medal with its date are exactly what the code before Task 11 gave.
    @Test(arguments: histories)
    static func historyBeforeTheChangeoverIsUnchanged(_ item: [Int]) {
        let calendar = calendar(firstWeekday: item[1])
        let (workouts, checkIns) = year(seed: UInt64(item[0]), calendar: calendar)
        let now = changeover(plus: 0, hour: 0, in: calendar).addingTimeInterval(-60)
        let old = OldWeeks(calendar: calendar)
        let xp = RewardJourney.xp(workouts: workouts, checkIns: checkIns, now: now, calendar: calendar)
        #expect(xp == old.xp(workouts: workouts, checkIns: checkIns, now: now), "XP")
        #expect(xp > 0 && RewardJourney.level(xp) > 1)
        let timeline = AwardXPTimeline(workouts: workouts, checkIns: checkIns, now: now, calendar: calendar)
        let oldTimeline = old.timeline(workouts: workouts, checkIns: checkIns, now: now)
        #expect(timeline.xp == oldTimeline.xp && timeline.levelDates == oldTimeline.levelDates, "Level dates")
        let activity = RunnerActivity(workouts: workouts, now: now, calendar: calendar)
        let oldActivity = old.weeksAndStreak(workouts: workouts, now: now)
        #expect(activity[.weeks] == oldActivity.weeks && activity[.streak] == oldActivity.streak, "Runner weeks")

        let medals = RunBadge.badges(workouts: workouts, checkIns: checkIns, fitnessResults: [], units: .imperial, calendar: calendar)
        let level = RewardJourney.level(old.xp(workouts: workouts, checkIns: checkIns, now: .now))
        var checked = 0
        for medal in medals {
            let expected: (earned: Bool, date: Date?)
            if medal.id == "week" {
                expected = (old.bestWeek(workouts) >= 150, old.activeWeekDate(workouts))
            } else if medal.id.hasPrefix("level-"), let number = Int(medal.id.dropFirst(6)) {
                expected = (level >= number, old.timeline(workouts: workouts, checkIns: checkIns, now: .now).levelDates[number])
            } else { continue } // Every other medal counts days, totals or dates, never weeks.
            checked += 1
            #expect(medal.earned == expected.earned && medal.earnedAt == (expected.earned ? expected.date : nil), "\(medal.title)")
        }
        #expect(checked == 9, "Active Week and eight level medals")
    }

    /// Why the changeover exists: regrouping these histories Monday to Sunday takes XP away.
    @Test static func aStraightSwitchWouldTakeXPAway() {
        let calendar = calendar(firstWeekday: 1), mondays = Self.calendar(firstWeekday: 2)
        let now = changeover(plus: 0, hour: 0, in: calendar).addingTimeInterval(-60)
        let lower = (1...40).filter { seed in
            let (workouts, checkIns) = year(seed: UInt64(seed), calendar: calendar)
            return OldWeeks(calendar: mondays).xp(workouts: workouts, checkIns: checkIns, now: now)
                < RewardJourney.xp(workouts: workouts, checkIns: checkIns, now: now, calendar: calendar)
        }
        #expect(lower.count > 10, "\(lower.count) of 40 histories would lose XP")
    }

    /// Running XP matches the total on both sides of the changeover and never goes down as
    /// history grows.
    @Test(arguments: firstWeekdays)
    static func xpKeepsGrowingAcrossTheChangeover(firstWeekday: Int) {
        let calendar = calendar(firstWeekday: firstWeekday)
        let workouts = (-30...30).map { workout(changeover(plus: $0, hour: 18, in: calendar), minutes: Double(20 + abs($0 * 7) % 60), effort: $0.isMultiple(of: 3) ? .vigorous : .moderate) }
        let checkIns = (-4...4).map { checkIn(changeover(plus: $0 * 7 + 6, hour: 20, in: calendar)) }
        var last = 0
        for days in -30...31 {
            let now = changeover(plus: days, hour: 22, in: calendar)
            let xp = RewardJourney.xp(workouts: workouts, checkIns: checkIns, now: now, calendar: calendar)
            #expect(xp >= last, "\(days) days")
            #expect(AwardXPTimeline(workouts: workouts, checkIns: checkIns, now: now, calendar: calendar).xp == xp, "\(days) days")
            last = xp
        }
        // After the changeover a Sunday check-in counts for the week that began on Monday.
        let monday = checkIn(changeover(plus: 7, in: calendar)), sunday = checkIn(changeover(plus: 13, in: calendar))
        let later = changeover(plus: 20, in: calendar)
        #expect(RewardJourney.xp(workouts: [], checkIns: [monday, sunday], now: later, calendar: calendar) == 40)
    }

    // MARK: Fixtures

    private static func workout(_ date: Date, minutes: Double = 30, effort: Effort = .moderate) -> WorkoutRecord {
        WorkoutRecord(date: date, title: "Walk & jog", seconds: minutes * 60, distanceKM: minutes / 12, effort: effort)
    }
    private static func checkIn(_ date: Date) -> WeeklyCheckIn {
        WeeklyCheckIn(date: date, energy: 3, recovery: "Good", restingHR: 60, warningSymptoms: false, note: "")
    }

    /// A year up to the night before the changeover, at all hours, heavy on weekends (where the
    /// two groupings differ), with some weeks over the 300-minute cap, and check-ins most weeks.
    private static func year(seed: UInt64, calendar: Calendar) -> ([WorkoutRecord], [WeeklyCheckIn]) {
        var random = Generator(state: seed &* 7_919)
        let perWeek = 2 + Double(seed % 5)
        var workouts: [WorkoutRecord] = [], checkIns: [WeeklyCheckIn] = []
        for days in -365...(-1) {
            let day = changeover(plus: days, hour: 0, in: calendar)
            let weekend = calendar.isDateInWeekend(day)
            if random.next() < perWeek / 7 * (weekend ? 1.6 : 0.8) {
                let minutes = [4.0, 12, 25, 45, 75, 120][Int(random.next() * 6)] + random.next()
                workouts.append(workout(day.addingTimeInterval(random.next() * 86_000), minutes: minutes,
                                        effort: Effort.allCases[Int(random.next() * 3)]))
            }
            if random.next() < 0.17 { checkIns.append(checkIn(day.addingTimeInterval(random.next() * 86_000))) }
        }
        return (workouts.sorted { $0.date < $1.date }, checkIns.sorted { $0.date < $1.date })
    }

    private struct Generator {
        var state: UInt64
        mutating func next() -> Double {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double(state >> 11) / Double(1 << 53)
        }
    }
}

/// The week code as it was before Task 11 (commit 7bf83d3), copied so the tests can compare.
private struct OldWeeks {
    let calendar: Calendar

    func xp(workouts: [WorkoutRecord], checkIns: [WeeklyCheckIn], now: Date) -> Int {
        let saved = workouts.filter { $0.date <= now && $0.seconds.isFinite && $0.seconds > 0 }
        let weeks = Dictionary(grouping: saved) { calendar.dateInterval(of: .weekOfYear, for: $0.date)?.start ?? $0.date }
        let heart = weeks.values.reduce(0) { sum, runs in
            let minutes = runs.reduce(0.0) { $0 + max(0, $1.heartMinutes) }
            return sum + Int(min(300, minutes)) * 5
        }
        let days = Set(saved.filter { $0.seconds >= 600 }.map { calendar.startOfDay(for: $0.date) })
        let checkWeeks = Set(checkIns.filter { $0.date <= now }.compactMap {
            calendar.dateInterval(of: .weekOfYear, for: $0.date)?.start
        })
        return heart + days.count * 25 + checkWeeks.count * 40
    }

    func timeline(workouts: [WorkoutRecord], checkIns: [WeeklyCheckIn], now: Date) -> (xp: Int, levelDates: [Int: Date]) {
        var xp = 0
        var levelDates: [Int: Date] = [:]
        var weeklyMinutes: [Date: Double] = [:]
        var participationDays: Set<Date> = []
        var checkWeeks: Set<Date> = []
        var runIndex = 0, checkIndex = 0, nextLevel = 1
        while runIndex < workouts.count || checkIndex < checkIns.count {
            let runDate = runIndex < workouts.count ? workouts[runIndex].date : .distantFuture
            let checkDate = checkIndex < checkIns.count ? checkIns[checkIndex].date : .distantFuture
            let date = min(runDate, checkDate)
            guard date <= now else { break }
            while runIndex < workouts.count && workouts[runIndex].date == date {
                let run = workouts[runIndex]
                runIndex += 1
                guard run.seconds.isFinite && run.seconds > 0 else { continue }
                let week = calendar.dateInterval(of: .weekOfYear, for: run.date)?.start ?? run.date
                let previous = weeklyMinutes[week, default: 0]
                let minutes = previous + max(0, run.heartMinutes)
                weeklyMinutes[week] = minutes
                xp += (Int(min(300, minutes)) - Int(min(300, previous))) * 5
                if run.seconds >= 600, participationDays.insert(calendar.startOfDay(for: run.date)).inserted { xp += 25 }
            }
            while checkIndex < checkIns.count && checkIns[checkIndex].date == date {
                let check = checkIns[checkIndex]
                checkIndex += 1
                if let week = calendar.dateInterval(of: .weekOfYear, for: check.date)?.start,
                   checkWeeks.insert(week).inserted { xp += 40 }
            }
            while nextLevel <= RewardJourney.thresholds.count && xp >= RewardJourney.thresholds[nextLevel - 1] {
                levelDates[nextLevel] = date
                nextLevel += 1
            }
        }
        return (xp, levelDates)
    }

    func bestWeek(_ runs: [WorkoutRecord]) -> Double {
        let weekly = Dictionary(grouping: runs) { calendar.dateInterval(of: .weekOfYear, for: $0.date)?.start ?? calendar.startOfDay(for: $0.date) }
        return weekly.values.map { $0.reduce(0) { $0 + $1.heartMinutes } }.max() ?? 0
    }

    func activeWeekDate(_ runs: [WorkoutRecord]) -> Date? {
        var weeks: [Date: Double] = [:]
        for run in runs.sorted(by: { $0.date < $1.date }) {
            let week = calendar.dateInterval(of: .weekOfYear, for: run.date)?.start ?? calendar.startOfDay(for: run.date)
            weeks[week, default: 0] += run.heartMinutes
            if weeks[week, default: 0] >= 150 { return run.date }
        }
        return nil
    }

    func weeksAndStreak(workouts: [WorkoutRecord], now: Date) -> (weeks: Int, streak: Int) {
        let runs = workouts.filter { $0.seconds.isFinite && $0.seconds >= 600 && $0.date <= now }
        let days = Set(runs.map { calendar.startOfDay(for: $0.date) }).sorted()
        let weeks = Dictionary(grouping: days) { calendar.dateInterval(of: .weekOfYear, for: $0)?.start ?? $0 }
        let consistentWeeks = weeks.filter { $0.value.count >= 2 }.keys.sorted()
        var best = 0
        var streak = 0
        var previous: Date?
        for week in consistentWeeks {
            let adjacent = previous.flatMap { calendar.date(byAdding: .weekOfYear, value: 1, to: $0) } == week
            streak = adjacent ? streak + 1 : 1
            best = max(best, streak)
            previous = week
        }
        return (weeks.count, best)
    }
}
