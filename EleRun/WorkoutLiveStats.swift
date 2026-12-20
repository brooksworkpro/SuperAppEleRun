import Foundation

/// Display-only readings. Never changes the session clock or recorded capture.
struct WorkoutLiveStat {
    let value: String
    var unit = ""
    let label: String
    /// iOS 26+ live heart rate older than 30 seconds: still the real reading, shown dimmed.
    var dimmed = false

    /// Keep transitions easy to see, even when a runner has enlarged a metric.
    /// Never feature an unavailable or stale reading.
    func prominent(in session: ActiveSession, at date: Date) -> Self? {
        guard !session.isPaused, value != "—", !dimmed else { return nil }
        let (phase, into) = session.phase(at: date)
        return phase.seconds - into > 10 ? self : nil
    }

    static func pace(_ formatted: String, label: String) -> Self {
        let parts = formatted.split(separator: " ", maxSplits: 1)
        return Self(value: parts.first.map(String.init) ?? "—",
                    unit: parts.count > 1 ? String(parts[1]) : "", label: label)
    }
}

struct WorkoutLiveStats {
    let session: ActiveSession
    let date: Date
    let capture: WorkoutCapture?
    let distanceMeters: Double
    let currentSpeed: Double?
    let speedDate: Date?
    let currentHR: HeartReading?
    let units: RunUnits
    /// Live heart rate (iOS 26+) dims a reading older than 30 seconds. Off: unchanged display.
    var dimsStaleHeartRate = false
    /// When this view was drawn. GPS fixes redraw the panel between timeline ticks,
    /// so evidence can be newer than `date`.
    var now = Date.now

    /// Freshness checks for route points, GPS speed and heart rate. Session clocks keep `date`.
    private var evidenceDate: Date { max(date, now) }

    var completed: Bool { session.elapsed(at: date) >= session.totalSeconds }
    var outdoor: Bool { session.options?.mode == .outdoor }

    var pace: WorkoutLiveStat {
        if completed { return averagePace(completed: true) }
        guard outdoor, let speed = rollingSpeed else { return .pace("—", label: "Pace") }
        return .pace(units.pace(seconds: 1000 / speed, kilometers: 1), label: "Pace")
    }

    var third: WorkoutLiveStat {
        let readings = capture?.heartRate.filter(isWorkoutReading) ?? []
        if completed {
            if !readings.isEmpty {
                let average = readings.reduce(0) { $0 + $1.bpm } / Double(readings.count)
                return WorkoutLiveStat(value: "\(Int(average.rounded()))", unit: "bpm", label: "Avg heart rate")
            }
            return activeTime(label: "Active time")
        }
        // Once this workout has received HR, stale readings stay unavailable
        // rather than switching the column back to pace or elapsed time.
        if !readings.isEmpty || currentHR.map(isWorkoutReading) == true {
            let recent = currentHR.flatMap { reading -> HeartReading? in
                guard isWorkoutReading(reading), evidenceDate.timeIntervalSince(reading.date) <= 60 else { return nil }
                return reading
            }
            return WorkoutLiveStat(value: recent.map { "\(Int($0.bpm))" } ?? "—", unit: "bpm", label: "Heart rate",
                                   dimmed: dimsStaleHeartRate && recent.map { LiveHeartRate.isStale($0, at: evidenceDate) } == true)
        }
        return outdoor ? averagePace(completed: false) : activeTime(label: "Elapsed")
    }

    private func isWorkoutReading(_ reading: HeartReading) -> Bool {
        reading.date >= session.startedAt && reading.date <= evidenceDate && reading.bpm.isFinite && (30...240).contains(reading.bpm)
    }

    private func activeTime(label: String) -> WorkoutLiveStat {
        WorkoutLiveStat(value: WorkoutRecord.clock(session.elapsed(at: date)), label: label)
    }

    private func averagePace(completed: Bool) -> WorkoutLiveStat {
        let formatted = outdoor
            ? units.pace(seconds: session.elapsed(at: date), kilometers: distanceMeters / 1000) : "—"
        if completed, formatted == "—" {
            // Missing distance cannot yield a real pace, including indoors.
            return WorkoutLiveStat(value: outdoor ? "Not recorded" : "Add after", label: "Avg pace")
        }
        return .pace(formatted, label: "Avg pace")
    }

    /// Trailing 15-second accepted-route speed. Clip boundary pairs, never
    /// bridge pauses/quality gaps, and ignore pre-resume or expired evidence.
    private var rollingSpeed: Double? {
        let latestAllowed = evidenceDate
        guard !session.isPaused, session.autoPaused != true,
              let points = capture?.points, let latest = points.last,
              let resumedAt = session.resumedAt,
              latest.date >= resumedAt, latest.date <= latestAllowed,
              latestAllowed.timeIntervalSince(latest.date) <= 15 else { return nil }
        let cutoff = max(latestAllowed.addingTimeInterval(-15), resumedAt)
        let freshSpeed: Double? = {
            guard let speedDate, speedDate >= cutoff, speedDate <= latestAllowed,
                  let currentSpeed, currentSpeed.isFinite, currentSpeed >= 0 else { return nil }
            return currentSpeed
        }()
        var meters = 0.0
        var seconds = 0.0
        for index in points.indices.reversed() {
            guard index > points.startIndex else { break }
            let end = points[index]
            if end.date <= cutoff { break }
            let start = points[index - 1]
            let wallSeconds = end.date.timeIntervalSince(start.date)
            let activeSeconds = end.elapsed - start.elapsed
            guard start.date >= resumedAt, end.date <= latestAllowed,
                  start.segment == end.segment, wallSeconds > 0, wallSeconds <= 15,
                  activeSeconds.isFinite, activeSeconds > 0, activeSeconds <= 15 else { continue }
            let distance: Double
            if let before = start.cumulativeDistanceMeters, let after = end.cumulativeDistanceMeters {
                distance = after - before
            } else {
                distance = end.location.distance(from: start.location)
            }
            guard distance.isFinite, distance >= 0, distance / activeSeconds < 8 else { continue }
            let fraction = min(1, end.date.timeIntervalSince(cutoff) / wallSeconds)
            meters += distance * fraction
            seconds += activeSeconds * fraction
        }
        if seconds > 0 {
            let speed = meters / seconds
            return speed >= 0.3 ? speed : nil
        }
        guard let freshSpeed, freshSpeed >= 0.3, freshSpeed < 8 else { return nil }
        return freshSpeed
    }
}
