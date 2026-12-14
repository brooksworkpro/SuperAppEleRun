import Foundation

/// Recorded bounds, not edited workout dates or durations. Pauses are half-open:
/// the instant of pausing is excluded; a reading at the instant of resuming is active.
struct WorkoutHeartRateWindow: Equatable {
    let start: Date
    let end: Date
    let pauses: [WorkoutPause]

    init?(_ capture: WorkoutCapture) {
        guard let start = capture.startedAt, let end = capture.finishedAt,
              end > start, end.timeIntervalSince(start).isFinite else { return nil }
        self.start = start
        self.end = end
        pauses = capture.pauses
    }

    func isRecent(at now: Date = .now) -> Bool {
        let age = now.timeIntervalSince(end)
        return age >= 0 && age <= 48 * 60 * 60
    }

    static func includes(_ date: Date, bpm: Double, start: Date, end: Date,
                         pauses: [WorkoutPause]) -> Bool {
        guard bpm.isFinite, (30...240).contains(bpm), date >= start, date <= end else { return false }
        return !pauses.contains { date >= $0.start && ($0.end.map { date < $0 } ?? true) }
    }

    func includes(_ reading: HeartReading) -> Bool {
        Self.includes(reading.date, bpm: reading.bpm, start: start, end: end, pauses: pauses)
    }

    /// Union overlapping pauses before projecting readings onto active time.
    var activeIntervals: [DateInterval] {
        var cursor = start
        var intervals: [DateInterval] = []
        for pause in pauses.sorted(by: { $0.start < $1.start }) {
            let began = max(start, min(end, pause.start))
            let ended = max(began, min(end, pause.end ?? end))
            if began > cursor { intervals.append(DateInterval(start: cursor, end: began)) }
            cursor = max(cursor, ended)
        }
        if cursor < end { intervals.append(DateInterval(start: cursor, end: end)) }
        return intervals
    }
}

/// Display-only coverage and a narrow merge. No pace, effort, credit or training inputs.
struct WorkoutHeartRate {
    /// Empty for a saved workout, whose summary comes from the journal.
    let readings: [HeartReading]
    let count: Int
    let average: Double?
    let maximum: Double?
    let hasFullCoverage: Bool
    let source: String?
    let live: Bool

    init(capture: WorkoutCapture?) {
        source = capture?.heartRateSource
        live = capture?.liveHeartRate == true
        if let series = capture?.series {
            readings = []
            count = series.heartRate?.readings ?? 0
            average = series.heartRate?.average
            maximum = series.heartRate?.maximum
            hasFullCoverage = series.heartRate?.fullCoverage ?? false
            return
        }
        guard let capture else {
            readings = []; count = 0; average = nil; maximum = nil; hasFullCoverage = false
            return
        }
        let window = WorkoutHeartRateWindow(capture)
        var seen: Set<Date> = []
        readings = capture.heartRate.filter {
            $0.bpm.isFinite && (30...240).contains($0.bpm)
                && (window?.includes($0) ?? true) && seen.insert($0.date).inserted
        }.sorted { $0.date < $1.date }
        count = readings.count
        average = readings.isEmpty ? nil : readings.reduce(0) { $0 + $1.bpm } / Double(readings.count)
        maximum = readings.map(\.bpm).max()
        hasFullCoverage = Self.coversActiveMinutes(readings, capture: capture, window: window)
    }
    var sourceCaption: String {
        let named = source.flatMap { $0.isEmpty ? nil : $0 }
        if live { return named.map { "Live readings during the workout, plus \($0) via Apple Health." } ?? "Live readings during the workout." }
        guard let named else { return "From Apple Health." }
        return "From \(named) via Apple Health."
    }

    /// Whole minutes of active time only: a plan that ends on its own stops a fraction of a
    /// second into its last minute, which can't hold a reading. A reading in at least 90%
    /// of the whole minutes counts as full coverage.
    private static func coversActiveMinutes(_ readings: [HeartReading], capture: WorkoutCapture,
                                           window: WorkoutHeartRateWindow?) -> Bool {
        guard let window, !readings.isEmpty else { return false }
        let intervals = window.activeIntervals
        let wallActive = intervals.reduce(0) { $0 + $1.duration }
        let recorded = capture.recordedSeconds.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
        let duration = min(recorded ?? wallActive, wallActive)
        guard duration.isFinite, duration >= 60 else { return false }
        let wholeMinutes = Int(duration / 60)
        let required = (wholeMinutes * 9 + 9) / 10 // 90%, rounded up
        guard required <= readings.count else { return false }
        var buckets: Set<Int> = []
        for reading in readings {
            let offset = intervals.reduce(0.0) { elapsed, interval in
                elapsed + max(0, min(reading.date, interval.end).timeIntervalSince(interval.start))
            }
            let minute = Int(offset / 60)
            guard offset <= duration, minute < wholeMinutes else { continue }
            buckets.insert(minute)
        }
        return buckets.count >= required
    }

    static func merging(_ samples: [HealthReading], into capture: WorkoutCapture) -> WorkoutCapture {
        guard let window = WorkoutHeartRateWindow(capture) else { return capture }
        let eligible = samples.filter { window.includes(HeartReading(date: $0.date, bpm: $0.value)) }
        // Empty or failed reads never erase previously saved samples or attribution.
        guard !eligible.isEmpty else { return capture }
        // Workout files keep reading times to 0.1 s, so a saved reading matches at that step.
        func key(_ date: Date) -> Int64 {
            Int64((date.timeIntervalSinceReferenceDate * SeriesPrecision.time).rounded())
        }
        var byTime: [Int64: HeartReading] = [:]
        for reading in capture.heartRate where byTime[key(reading.date)] == nil { byTime[key(reading.date)] = reading }
        for sample in eligible where byTime[key(sample.date)] == nil {
            byTime[key(sample.date)] = HeartReading(date: sample.date, bpm: sample.value)
        }
        var merged = capture
        merged.heartRate = byTime.values.sorted { $0.date < $1.date }
        let names = Set(eligible.map(\.source).filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
        if !names.isEmpty { merged.heartRateSource = names.sorted().joined(separator: ", ") }
        return merged
    }
}
