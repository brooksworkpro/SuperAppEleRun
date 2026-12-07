import Foundation

/// Display-only facts replay the existing rules; no award ledger or new eligibility.
@MainActor struct AwardFacts {
    let runs: [WorkoutRecord]
    let checks: [WeeklyCheckIn]
    let fitness: [FitnessResult]
    let units: RunUnits
    let level: Int
    private let calendar = Calendar.current
    private var levelDates: [Int: Date] = [:]

    init(store: EleRunStore) {
        runs = store.workouts.sorted { $0.date < $1.date }
        checks = store.state.checkIns.sorted { $0.date < $1.date }
        fitness = store.fitnessResults
        units = store.preferences.units; level = store.level
        let dates = Set(runs.map(\.date) + checks.map(\.date)).filter { $0 <= .now }.sorted()
        for date in dates {
            let xp = RewardJourney.xp(workouts: runs, checkIns: checks, now: date)
            let current = RewardJourney.level(xp)
            for n in 1...current where levelDates[n] == nil { levelDates[n] = date }
        }
    }
    func applying(to badge: RunBadge) -> RunBadge {
        var result = badge
        result.earnedAt = badge.earned ? date(badge.id) : nil
        result.progressCaption = badge.earned ? "" : progress(badge.id)
        return result
    }
    private func whole(_ value: Double) -> String {
        guard value.isFinite else { return "0" }
        return floor(max(0, value)).formatted(.number.precision(.fractionLength(0)))
    }
    private func cumulative(_ target: Double, _ value: (WorkoutRecord) -> Double) -> Date? {
        var total = 0.0
        for run in runs { total += value(run); if total >= target { return run.date } }
        return nil
    }
    private func threshold(_ id: String, prefix: String) -> Double? { Double(id.dropFirst(prefix.count)) }
    private var bestWeek: Double {
        Dictionary(grouping: runs) { calendar.dateInterval(of: .weekOfYear, for: $0.date)?.start ?? calendar.startOfDay(for: $0.date) }
            .values.map { $0.reduce(0) { $0 + $1.heartMinutes } }.max() ?? 0
    }
    private func singleKM(_ id: String) -> Double? {
        ["single-1":1.609344,"single-5K":5,"single-5mi":8.04672,"single-10K":10,"single-10":16.09344,"single-½":21.0975,"single-42K":42.195][id]
    }
    private func date(_ id: String) -> Date? {
        if id == "first" { return runs.first?.date }
        if id == "check" { return checks.first?.date }
        if id == "measured" { return fitness.map(\.date).min() }
        if let km = singleKM(id) { return runs.first { ($0.distanceKM ?? 0) >= km }?.date }
        if id.hasPrefix("miles-"), let n = threshold(id, prefix: "miles-") { return cumulative(n * 1.609344) { $0.completedDistanceKM ?? 0 } }
        if id.hasPrefix("hours-"), let n = threshold(id, prefix: "hours-") { return cumulative(n * 3600) { $0.seconds } }
        if id.hasPrefix("heart-"), let n = threshold(id, prefix: "heart-") { return cumulative(n) { $0.heartMinutes } }
        if id.hasPrefix("runs-"), let n = Int(id.dropFirst(5)), runs.count >= n { return runs[n-1].date }
        if id.hasPrefix("checks-"), let n = Int(id.dropFirst(7)), checks.count >= n { return checks[n-1].date }
        if id.hasPrefix("level-"), let n = Int(id.dropFirst(6)) { return levelDates[n] }
        if id == "week" {
            var weeks: [Date: Double] = [:]
            for run in runs {
                let week = calendar.dateInterval(of: .weekOfYear, for: run.date)?.start ?? calendar.startOfDay(for: run.date)
                weeks[week, default: 0] += run.heartMinutes
                if weeks[week, default: 0] >= 150 { return run.date }
            }
        }
        if id == "back" || id == "comeback" {
            for (a,b) in zip(runs, runs.dropFirst()) where (calendar.dateComponents([.day], from: a.date, to: b.date).day ?? 0) >= (id == "back" ? 7 : 30) { return b.date }
        }
        return runs.first { matches(id, $0.date) }?.date
    }
    private func matches(_ id: String, _ date: Date) -> Bool {
        if id == "weekend" { return calendar.isDateInWeekend(date) }
        if id == "morning" { return (5..<9).contains(calendar.component(.hour, from: date)) }
        if id == "evening" { return calendar.component(.hour, from: date) >= 20 }
        let seasons = ["Winter Runner":[12,1,2],"Spring Runner":[3,4,5],"Summer Runner":[6,7,8],"Fall Runner":[9,10,11]]
        if let months = seasons[id] { return months.contains(calendar.component(.month, from: date)) }
        let parts = id.split(separator: "-")
        if parts.count == 3, parts[0] == "date", let m = Int(parts[1]), let d = Int(parts[2]) {
            return calendar.component(.month, from: date) == m && calendar.component(.day, from: date) == d
        }
        return false
    }
    private func progress(_ id: String) -> String {
        if id.hasPrefix("runs-"), let n = threshold(id, prefix: "runs-") { return "\(runs.count) of \(whole(n))" }
        if id.hasPrefix("checks-"), let n = threshold(id, prefix: "checks-") { return "\(checks.count) of \(whole(n))" }
        if id.hasPrefix("hours-"), let n = threshold(id, prefix: "hours-") { return "\(whole(runs.reduce(0) { $0 + $1.seconds } / 3600)) of \(whole(n)) h" }
        if id.hasPrefix("heart-"), let n = threshold(id, prefix: "heart-") { return "\(whole(runs.reduce(0) { $0 + $1.heartMinutes })) of \(whole(n)) min" }
        if id.hasPrefix("miles-"), let n = threshold(id, prefix: "miles-") {
            return "\(whole(units.distanceValue(runs.reduce(0) { $0 + ($1.completedDistanceKM ?? 0) }))) of \(whole(units.distanceValue(n * 1.609344))) \(units.distanceSymbol)"
        }
        if singleKM(id) != nil {
            let best = units.distanceValue(runs.compactMap(\.distanceKM).max() ?? 0)
            return "Best \(best.formatted(.number.rounded(rule: .down).precision(.fractionLength(1)))) \(units.distanceSymbol)"
        }
        if id.hasPrefix("level-") { return "Now level \(level)" }
        if id == "week" { return "Best \(whole(bestWeek)) of 150 min" }
        let parts = id.split(separator: "-")
        if parts.count == 3, parts[0] == "date", let m = Int(parts[1]), let d = Int(parts[2]),
           let date = calendar.date(from: DateComponents(year: 2024, month: m, day: d)) { return date.formatted(.dateTime.month(.abbreviated).day()) }
        return ""
    }
}
