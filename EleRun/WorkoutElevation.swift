import Foundation

// Optional on WorkoutCapture, so journals without elevation totals still decode.
struct RecordedElevation: Codable, Equatable {
    var ascentMeters: Double = 0
    var descentMeters: Double? = 0
    var observedDistanceMeters: Double = 0
}

/// One streaming filter for ascent and descent. Only accepted moving route points enter it.
struct RouteElevationTracker {
    var totals: RecordedElevation
    private var window: [Sample] = []
    private var lastInput: Sample?
    private var lastFiltered: Sample?
    private var anchor: Sample?
    private var lastEmittedDate: Date?

    private struct Sample {
        var altitude: Double
        var accuracy: Double
        var distance: Double
        var date: Date
        var segment: Int
    }

    init(totals: RecordedElevation = RecordedElevation()) {
        self.totals = totals
    }

    mutating func gap() {
        flush()
        window.removeAll(keepingCapacity: true)
        lastInput = nil
        lastFiltered = nil
        anchor = nil
        lastEmittedDate = nil
    }

    /// Emit the centered filter's trailing fixes exactly once before a boundary.
    mutating func flush() {
        for index in window.indices { emit(at: index) }
    }

    private mutating func emit(at index: Int) {
        guard lastEmittedDate.map({ window[index].date > $0 }) ?? true else { return }
        let neighborhood = window[max(0, index - 2)...min(window.count - 1, index + 2)]
        var filtered = window[index]
        filtered.altitude = neighborhood.map(\.altitude).sorted()[neighborhood.count / 2]
        filtered.accuracy = neighborhood.map(\.accuracy).sorted()[neighborhood.count / 2]
        accumulate(filtered)
        lastEmittedDate = filtered.date
    }

    mutating func accept(_ point: RoutePoint) {
        guard let altitude = point.altitude, altitude.isFinite,
              let distance = point.cumulativeDistanceMeters, distance.isFinite,
              let accuracy = point.verticalAccuracy, accuracy.isFinite,
              (0...10).contains(accuracy) else { gap(); return }
        let sample = Sample(altitude: altitude, accuracy: accuracy, distance: distance,
                            date: point.date, segment: point.segment)
        if let lastInput {
            let seconds = sample.date.timeIntervalSince(lastInput.date)
            if lastInput.segment != sample.segment || seconds <= 0 || seconds > 15 || distance < lastInput.distance {
                gap()
            }
        }
        lastInput = sample
        window.append(sample)
        if window.count > 5 { window.removeFirst() }
        guard window.count == 5 else { return }
        // On the first full window include its leading edge, then emit each center once.
        emit(at: 0)
        emit(at: 1)
        emit(at: 2)
    }

    private mutating func accumulate(_ sample: Sample) {
        guard let anchor, let lastFiltered else {
            anchor = sample
            lastFiltered = sample
            return
        }
        let travel = sample.distance - lastFiltered.distance
        let span = sample.distance - anchor.distance
        let change = sample.altitude - anchor.altitude
        guard travel > 0, span > 0 else { return }
        // Reject implausible jumps; do not count the jump or bridge it later.
        let step = sample.altitude - lastFiltered.altitude
        guard abs(step) <= max(15, travel * 0.5), abs(change) <= max(15, span * 0.5) else {
            self.anchor = sample
            self.lastFiltered = sample
            return
        }
        totals.observedDistanceMeters += travel
        self.lastFiltered = sample
        // Accuracy-aware hysteresis prevents ordinary GPS noise becoming a hill.
        let threshold = max(3, anchor.accuracy, sample.accuracy)
        guard abs(change) >= threshold else { return }
        if change > 0 { totals.ascentMeters += change }
        else if let down = totals.descentMeters { totals.descentMeters = down - change }
        self.anchor = sample
    }
}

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
