#if DEBUG
import Foundation

/// In-memory only. Invoke explicitly from a disposable preview, never normal app startup.
enum AwardXPRegressionChecks {
    static func run() {
        let base = Date(timeIntervalSince1970: 1_700_000_000)
        let calendar = Calendar.current
        func day(_ n: Int) -> Date { calendar.date(byAdding: .day, value: n, to: base) ?? base }
        func workout(_ date: Date, _ seconds: Double, _ effort: Effort = .moderate) -> WorkoutRecord {
            WorkoutRecord(date: date, title: "Easy walk", seconds: seconds, effort: effort)
        }
        func check(_ date: Date) -> WeeklyCheckIn {
            WeeklyCheckIn(date: date, energy: 3, recovery: "Good", restingHR: 60, warningSymptoms: false, note: "")
        }
        let edges = [workout(base, .nan), workout(base, -.infinity), workout(base, 0),
                     workout(base, -600), workout(day(1), 599), workout(day(1), 600, .light),
                     workout(day(1), 600, .vigorous), workout(day(2), 0.9), workout(day(2), 59.1),
                     workout(day(3), 40_000, .vigorous), workout(day(3), 1200),
                     workout(day(8), 600), workout(day(8).addingTimeInterval(1), 600)]
        let edgeChecks = [check(base), check(base), check(day(1)), check(day(7)), check(day(8))]
        verify([], [], now: day(500))
        verify(edges, edgeChecks, now: day(5)) // future records must not contribute
        verify(edges, edgeChecks, now: day(500))
        verify([], edgeChecks, now: day(500))
        let long = (0..<400).map { n in workout(day(n / 2), Double(31 + n % 7000), Effort.allCases[n % 3]) }
        let checks = (0..<90).map { check(day($0 * 3)) }
        verify(Array(long.reversed()), Array(checks.reversed()), now: day(500))
        // Calendar week and local-day transitions, including DST where observed.
        for anchor in [1_710_028_800.0, 1_730_592_000.0] {
            let start = Date(timeIntervalSince1970: anchor)
            let runs = (0..<80).map { workout(start.addingTimeInterval(Double($0) * 3600), 601, .vigorous) }
            verify(runs, runs.map { check($0.date) }, now: start.addingTimeInterval(300_000))
        }
        NSLog("Award XP regression checks passed: empty, invalid, future, fractional, cap, daily bonus, check weeks, ties, long histories and calendar boundaries")
    }

    private static func verify(_ workouts: [WorkoutRecord], _ checkIns: [WeeklyCheckIn], now: Date) {
        let runs = workouts.sorted { $0.date < $1.date }
        let checks = checkIns.sorted { $0.date < $1.date }
        var expectedDates: [Int: Date] = [:]
        let dates = Set(runs.map(\.date) + checks.map(\.date)).filter { $0 <= now }.sorted()
        for date in dates {
            let reference = RewardJourney.xp(workouts: runs, checkIns: checks, now: date)
            let replay = AwardXPTimeline(workouts: runs, checkIns: checks, now: date)
            precondition(replay.xp == reference, "Running XP must match RewardJourney at every event date")
            for level in 1...RewardJourney.level(reference) where expectedDates[level] == nil { expectedDates[level] = date }
            precondition(replay.levelDates == expectedDates, "First level dates must match the original replay, including ties")
        }
        let replay = AwardXPTimeline(workouts: runs, checkIns: checks, now: now)
        precondition(replay.xp == RewardJourney.xp(workouts: runs, checkIns: checks, now: now))
        precondition(replay.levelDates == expectedDates)
    }
}
#endif
