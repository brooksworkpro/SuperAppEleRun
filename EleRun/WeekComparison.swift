import Foundation

/// Read from the saved workout summaries. Match local weekdays and, for the
/// current week, the local start time of the workout. Never open a route file.
struct WeekComparison {
    enum Metric: String, CaseIterable {
        case time = "Time", distance = "Distance", ascent = "Climb"

        func amount(in workout: WorkoutRecord) -> Double? {
            switch self {
            case .time:
                return workout.seconds
            case .distance:
                return workout.completedDistanceKM
            case .ascent:
                guard let capture = workout.capture, capture.mode == .outdoor,
                      capture.gaps == 0, let km = capture.recordedDistanceKM,
                      let saved = workout.completedDistanceKM, abs(saved - km) <= km * 0.1 else { return nil }
                let elevation = WorkoutElevation(capture: capture, forDisplay: true)
                guard elevation.coveredDistanceMeters >= capture.distanceMeters * 0.8,
                      let ascent = elevation.ascent, ascent.isFinite, ascent >= 0 else { return nil }
                return ascent
            }
        }

        func format(_ value: Double, units: RunUnits) -> String {
            switch self {
            case .time:
                if value > 0 && value < 1 { return "<1 sec" }
                return Duration.seconds(value.rounded()).formatted(
                    .units(allowed: [.hours, .minutes, .seconds], width: .abbreviated, maximumUnitCount: 2))
            case .distance:
                return TodayWorkoutReading.distance(value, units: units)
            case .ascent:
                return units.elevation(value)
            }
        }
    }

    struct Total {
        var value = 0.0
        var measured = 0
        var count = 0
        var isComplete: Bool { measured > 0 && measured == count }
        var amount: Double? { measured > 0 ? value : nil }

        mutating func add(_ workout: WorkoutRecord, metric: Metric) {
            count += 1
            if let amount = metric.amount(in: workout), amount.isFinite, amount >= 0 {
                measured += 1
                value += amount
            }
        }
    }

    struct Day {
        let date: Date
        let workouts: [WorkoutRecord]
        let cumulative: Total
    }

    let current: [Day]
    let previous: [Day]
    let metric: Metric
    let through: Date?
    let labels: [Date]

    init(workouts: [WorkoutRecord], weekOf anchor: Date, now: Date, metric: Metric,
         calendar: Calendar = .current) {
        self.metric = metric
        let week = MondayWeek.containing(min(anchor, now), calendar: calendar)
        let prior = calendar.date(byAdding: .day, value: -7, to: week.start) ?? week.start
        let live = now < week.end
        through = live ? now : nil
        let days = (0..<7).map { calendar.date(byAdding: .day, value: $0, to: week.start) ?? week.start }
        labels = days
        let elapsed = days.prefix { $0 <= now }.count
        // Use a calendar offset instead of 168 hours across daylight saving.
        let priorCutoff = calendar.date(byAdding: .day, value: -7, to: now) ?? prior
        let records = workouts.filter {
            guard $0.date >= prior, $0.date < week.end, $0.date <= now,
                  $0.seconds > 0, $0.seconds <= 86_400 else { return false }
            return !live || $0.date >= week.start || $0.date <= priorCutoff
        }
        let grouped = Dictionary(grouping: records) { calendar.startOfDay(for: $0.date) }
        func track(start: Date) -> [Day] {
            var running = Total()
            return (0..<elapsed).map { index in
                let date = calendar.date(byAdding: .day, value: index, to: start) ?? start
                let entries = (grouped[date] ?? []).sorted { $0.date > $1.date }
                for entry in entries { running.add(entry, metric: metric) }
                return Day(date: date, workouts: entries, cumulative: running)
            }
        }
        current = track(start: week.start)
        previous = track(start: prior)
    }

    func dayIndex(at fraction: Double) -> Int {
        let bounded = fraction.isFinite ? max(0, min(1, fraction)) : 1
        return min(current.count - 1, Int(bounded * 7))
    }

    /// No claim of a change when either total has missing measurements.
    func comparison(at index: Int, units: RunUnits) -> String {
        let a = current[index].cumulative
        let b = previous[index].cumulative
        if a.count == 0 && b.count == 0 { return "No workouts saved through this day in either week." }
        if a.count == 0 { return "No workouts saved through this day in the selected week." }
        if b.count == 0 { return "No workouts saved through this day in the previous week." }
        guard a.isComplete, b.isComplete else {
            return metric == .ascent ? "Only workouts with reliable GPS elevation are included." :
                "Only workouts with a saved distance are included."
        }
        let delta = a.value - b.value
        let same = metric.format(a.value, units: units) == metric.format(b.value, units: units)
        if same { return "Both weeks have the same displayed total." }
        return "\(metric.format(abs(delta), units: units)) \(delta > 0 ? "more" : "less") than the previous week."
    }
}
