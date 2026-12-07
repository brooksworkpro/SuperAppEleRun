import Foundation

/// Display-only, chronological replay of RewardJourney.xp. Inputs are already date-ordered.
/// Each record is visited once; records at the same instant are applied together.
struct AwardXPTimeline {
    private(set) var xp = 0
    private(set) var levelDates: [Int: Date] = [:]

    init(workouts: [WorkoutRecord], checkIns: [WeeklyCheckIn], now: Date = .now) {
        let calendar = Calendar.current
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
    }
}
