import Foundation

/// In-memory, Monday-based comparisons. The phone never opens route files for this report.
struct PerformanceReport {
    struct Period {
        let records: [WorkoutRecord]
        let days: Int
        let seconds: Double
        let longestJog: Double?
        let completed: Int
        let planned: Int
        init(_ records: [WorkoutRecord], calendar: Calendar) {
            self.records = records
            days = Set(records.filter { $0.seconds >= 600 }.map { calendar.startOfDay(for: $0.date) }).count
            seconds = records.reduce(0) { $0 + $1.seconds }
            let recaps = records.compactMap(TrainingRecap.init)
            longestJog = recaps.compactMap(\.longestFinishedJog).max()
            completed = recaps.filter { $0.fraction >= 1 }.count
            planned = recaps.count
        }
    }
    struct Best: Identifiable {
        enum Kind: String { case duration = "Longest workout", distance = "Farthest GPS workout",
                                 jog = "Longest jog interval", gain = "Most elevation gain" }
        var id: String { kind.rawValue }
        let kind: Kind
        let workout: WorkoutRecord
        let value: Double
        func formatted(units: RunUnits) -> String {
            switch kind {
            case .duration, .jog: WorkoutRecord.clock(value)
            case .distance: TodayWorkoutReading.distance(value, units: units)
            case .gain: ExpeditionPeak.format(value, units: units)
            }
        }
    }
    struct Pair {
        let before: Double
        let after: Double
        let count: Int
    }
    let current: Period
    let previous: Period
    let week: Date
    let pace: Pair?
    let pulse: Pair?
    let bests: [Best]

    init(_ history: [WorkoutRecord], weekOf anchor: Date, now: Date, calendar: Calendar = .current) {
        var seen = Set<UUID>()
        let valid = history.filter { $0.date <= now && $0.seconds > 0 && $0.seconds <= 86_400 && seen.insert($0.id).inserted }
        let chart = WeekComparison(workouts: valid, weekOf: anchor, now: now, metric: .time, calendar: calendar)
        week = chart.labels[0]
        current = Period(chart.current.flatMap(\.workouts), calendar: calendar)
        previous = Period(chart.previous.flatMap(\.workouts), calendar: calendar)
        let old = previous.records, new = current.records
        typealias Sample = TrainingWindows.Sample
        let earlier = old.compactMap(Sample.init)
        let later = new.compactMap(Sample.init)
        func weighted(_ samples: [Sample]) -> Double {
            samples.reduce(0) { $0 + $1.seconds } / samples.reduce(0) { $0 + $1.meters }
        }
        var match: Pair?
        for recent in later.sorted(by: { $0.date > $1.date }) {
            let a = earlier.filter { $0.structure == recent.structure }
            guard !a.isEmpty else { continue }
            let b = later.filter { $0.structure == recent.structure }
            match = Pair(before: weighted(a), after: weighted(b), count: a.count + b.count)
            break
        }
        pace = match

        // Compare the last 28 days to the preceding 28, on the same plan and at a
        // similar pace. No scoring or extrapolation from sparse heart readings.
        let interval = MondayWeek.containing(min(anchor, now), calendar: calendar)
        let through = min(now, interval.end.addingTimeInterval(-0.001))
        let end = calendar.startOfDay(for: through)
        let split = calendar.date(byAdding: .day, value: -27, to: end) ?? end
        let start = calendar.date(byAdding: .day, value: -28, to: split) ?? split
        let recent = valid.filter { $0.date >= start && $0.date <= through }
        pulse = Self.heartComparison(recent, split: split)
        let upTo = valid.filter { $0.date <= through }.sorted { $0.date < $1.date }
        func best(_ kind: Best.Kind, _ get: (WorkoutRecord) -> Double?) -> Best? {
            var result: Best?
            for item in upTo {
                guard let value = get(item), value.isFinite, value > (result?.value ?? 0) else { continue }
                result = Best(kind: kind, workout: item, value: value)
            }
            return result
        }
        bests = [
            best(.duration) { $0.seconds },
            best(.distance) { record in
                guard let cap = record.capture, let km = cap.recordedDistanceKM, cap.gaps == 0,
                      record.distanceWasEdited != true, let saved = record.completedDistanceKM,
                      abs(km - saved) <= 0.001, let seconds = cap.recordedSeconds, seconds > 0,
                      abs(seconds - record.seconds) < 1, cap.distanceMeters / seconds < 8 else { return nil }
                return km
            },
            best(.jog) { TrainingRecap($0)?.longestFinishedJog },
            best(.gain) { ExpeditionProgress.gain(from: $0) }
        ].compactMap { $0 }
    }

    private static func heartComparison(_ history: [WorkoutRecord], split: Date) -> Pair? {
        struct Session {
            let plan: TrainingWindows.Sample
            let bpm: Double
            let source: String?
            let live: Bool
        }
        let sessions: [Session] = history.compactMap { record in
            guard let plan = TrainingWindows.Sample(record) else { return nil }
            let hr = WorkoutHeartRate(capture: record.capture)
            guard hr.hasFullCoverage, let bpm = hr.average, (30...240).contains(bpm) else { return nil }
            return Session(plan: plan, bpm: bpm, source: hr.source, live: hr.live)
        }.sorted { $0.plan.date > $1.plan.date }
        for candidate in sessions where candidate.plan.date >= split {
            let speed = candidate.plan.meters / candidate.plan.seconds
            let matches = sessions.filter {
                $0.plan.structure == candidate.plan.structure && $0.source == candidate.source &&
                $0.live == candidate.live && abs($0.plan.meters / $0.plan.seconds / speed - 1) <= 0.05
            }
            let a = matches.filter { $0.plan.date < split }
            let b = matches.filter { $0.plan.date >= split }
            guard a.count >= 2, b.count >= 2 else { continue }
            return Pair(before: a.reduce(0) { $0 + $1.bpm } / Double(a.count),
                        after: b.reduce(0) { $0 + $1.bpm } / Double(b.count), count: matches.count)
        }
        return nil
    }
}

extension PerformanceReport {
    /// Sunday shows the live recap. After midnight it remains accessible as
    /// the previous completed week. Rebuild from history after saves or edits.
    static func recapSunday(at now: Date, calendar: Calendar = .current) -> Date {
        let week = MondayWeek.containing(now, calendar: calendar)
        let sunday = calendar.date(byAdding: .day, value: -1, to: week.end) ?? now
        if now >= sunday { return sunday }
        return calendar.date(byAdding: .day, value: -1, to: week.start) ?? now
    }

    func recap(units: RunUnits) -> [String] {
        guard !current.records.isEmpty else { return [] }
        let count = current.records.count
        let duration = WeekComparison.Metric.time.format(current.seconds, units: units)
        var result = ["You logged \(duration) across \(count) \(count == 1 ? "workout" : "workouts")."]
        if let currentJog = current.longestJog {
            let longest = WorkoutRecord.clock(currentJog)
            if let before = previous.longestJog, Int(before) != Int(currentJog) {
                result.append("Your longest full jog interval without a recorded pause went from \(WorkoutRecord.clock(before)) to \(longest).")
            } else {
                result.append("Your longest full jog interval without a recorded pause was \(longest).")
            }
        }
        if let pace {
            let before = (pace.before * units.metersPerDistance).rounded()
            let after = (pace.after * units.metersPerDistance).rounded()
            let change = Int(abs(before - after))
            if change == 0 {
                result.append("Average pace was unchanged on matching plans.")
            } else {
                result.append("On matching plans, you averaged \(change) sec/\(units.distanceSymbol) \(after < before ? "faster" : "slower").")
            }
        } else if previous.days > 0, current.days != previous.days {
            let difference = abs(current.days - previous.days)
            result.append("You logged \(difference) \(current.days > previous.days ? "more" : "fewer") active \(difference == 1 ? "day" : "days") than last week.")
        }
        return result
    }
}

/// A descriptive pair near the end of recorded activity and one minute later.
/// Keep the signed change, including unchanged or higher values.
struct RecoveryPair: Identifiable {
    struct Sample {
        let time: Date
        let bpm: Double
        let source: String
    }
    let id: Date
    let initial: Int
    let later: Int
    let seconds: Int
    let source: String
    init?(end: Date, readings: [Sample]) {
        let usable = readings.filter { (30...240).contains($0.bpm) && !$0.source.isEmpty }
        let start = usable.filter { (-10...0).contains($0.time.timeIntervalSince(end)) }
            .sorted { $0.time > $1.time }
        for a in start {
            let same = usable.filter { $0.source == a.source && (50...70).contains($0.time.timeIntervalSince(end))
                && (50...70).contains($0.time.timeIntervalSince(a.time)) }
            guard let b = same.min(by: {
                abs($0.time.timeIntervalSince(a.time) - 60) < abs($1.time.timeIntervalSince(a.time) - 60)
            }) else { continue }
            id = end
            initial = Int(a.bpm.rounded())
            later = Int(b.bpm.rounded())
            seconds = Int(b.time.timeIntervalSince(a.time).rounded())
            source = a.source
            return
        }
        return nil
    }
}
