import Foundation

struct WorkoutElevation {
    let ascent: Double?
    let descent: Double?
    let coveredDistanceMeters: Double

    init(capture: WorkoutCapture, forDisplay: Bool = false) {
        guard capture.mode == .outdoor else {
            ascent = nil; descent = nil; coveredDistanceMeters = 0
            return
        }
        // A workout file's summary, computed from the points as recorded when it was saved.
        if let saved = capture.series?.elevation {
            let values = forDisplay ? capture.series?.displayElevation ?? saved : saved
            ascent = values.ascent
            descent = values.descent
            coveredDistanceMeters = values.covered
            return
        }
        // Repair only the presentation of affected old loops, never saved totals or training load.
        let savedGain = capture.elevationTotals?.ascentMeters ?? capture.ascentMeters
        let savedLoss = capture.elevationTotals?.descentMeters ?? 0
        if forDisplay, savedGain > 0, savedLoss == 0,
           let repaired = Self.reconstructed(capture.points) {
            ascent = repaired.ascentMeters
            descent = repaired.descentMeters
            coveredDistanceMeters = repaired.observedDistanceMeters
            return
        }
        if let totals = capture.elevationTotals {
            let coverage = totals.observedDistanceMeters
            let validCoverage = coverage.isFinite ? max(0, coverage) : 0
            coveredDistanceMeters = validCoverage
            ascent = totals.ascentMeters.isFinite && (validCoverage > 0 || totals.ascentMeters > 0)
                ? max(0, totals.ascentMeters) : nil
            descent = totals.descentMeters.flatMap {
                $0.isFinite && validCoverage > 0 ? max(0, $0) : nil
            }
            return
        }
        // Preserve legacy ascent. Reconstruct only available descent, without bridging gaps.
        var anchor: RoutePoint?
        var lastPoint: RoutePoint?
        var down = 0.0
        var coverage = 0.0
        var hasPair = false
        for point in capture.points {
            defer { lastPoint = point }
            guard let altitude = point.altitude, altitude.isFinite else { anchor = nil; continue }
            guard let prior = anchor, prior.segment == point.segment,
                  let lastPoint, lastPoint.altitude != nil, point.date > lastPoint.date,
                  point.date.timeIntervalSince(lastPoint.date) <= 15,
                  let previous = prior.altitude else { anchor = point; continue }
            hasPair = true
            let meters: Double
            if let current = point.cumulativeDistanceMeters, let before = lastPoint.cumulativeDistanceMeters {
                meters = current - before
            } else { meters = point.location.distance(from: lastPoint.location) }
            if meters.isFinite, meters > 0 { coverage += meters }
            let change = altitude - previous
            if change <= -3 { down -= change; anchor = point }
            else if change >= 3 { anchor = point }
        }
        ascent = capture.ascentMeters.isFinite && (capture.ascentMeters > 0 || hasPair)
            ? max(0, capture.ascentMeters) : nil
        descent = hasPair ? down : nil
        coveredDistanceMeters = coverage
    }

    private static func reconstructed(_ points: [RoutePoint]) -> RecordedElevation? {
        var tracker = RouteElevationTracker()
        var previous: RoutePoint?
        var distance = 0.0
        for var point in points {
            if let previous, previous.segment == point.segment,
               point.date > previous.date, point.date.timeIntervalSince(previous.date) <= 15 {
                let meters = point.location.distance(from: previous.location)
                if meters.isFinite, meters > 0 { distance += meters }
            }
            previous = point
            if point.cumulativeDistanceMeters == nil { point.cumulativeDistanceMeters = distance }
            // Older routes omit this optional key; their existing altitude implies the old ≤10m gate.
            if point.verticalAccuracy == nil, point.altitude != nil { point.verticalAccuracy = 10 }
            tracker.accept(point)
        }
        tracker.flush()
        return tracker.totals.observedDistanceMeters > 0 ? tracker.totals : nil
    }

    func summary(units: RunUnits) -> String? {
        guard let ascent, ascent >= 30 else { return nil }
        return "Includes \(units.elevation(ascent)) of climbing."
    }

    func detail(units: RunUnits) -> String? {
        var pieces: [String] = []
        if let ascent { pieces.append("↑ \(units.elevation(ascent))") }
        if let descent { pieces.append("↓ \(units.elevation(descent))") }
        return pieces.isEmpty ? nil : pieces.joined(separator: " · ")
    }
}

extension WorkoutCapture {
    var terrainEffortKM: Double? {
        let elevation = WorkoutElevation(capture: self)
        guard let kilometers = recordedDistanceKM, let ascent = elevation.ascent,
              // An app data-quality rule, not a physiological threshold.
              elevation.coveredDistanceMeters >= distanceMeters * 0.8 else { return nil }
        // ITRA kilometre-effort convention: 1 km distance + 1 km per 100 m ascent.
        // A route-comparison measure, NOT VO2, intensity, calories or guideline minutes.
        return kilometers + ascent / 100
    }
}

extension WorkoutRecord {
    var terrainEffortKM: Double? {
        guard let capture, let recordedKM = capture.recordedDistanceKM,
              let completedKM = completedDistanceKM, completedKM > 0,
              abs(completedKM - recordedKM) <= recordedKM * 0.1,
              let terrainKM = capture.terrainEffortKM else { return nil }
        // A substantial distance correction means the captured route is not representative.
        return completedKM + (terrainKM - recordedKM)
    }
    var terrainLoadKM: Double? { terrainEffortKM ?? completedDistanceKM }
}

extension RunUnits {
    func terrainEffort(_ kilometers: Double) -> String {
        let value = distanceValue(kilometers)
        let number = value > 0 && value < 0.1
            ? "<" + 0.1.formatted(.number.precision(.fractionLength(1)))
            : value.formatted(.number.precision(.fractionLength(1)))
        return "\(number) \(distanceSymbol)-effort"
    }
}
