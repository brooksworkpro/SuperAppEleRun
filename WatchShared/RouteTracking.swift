import Foundation
import CoreLocation

struct RoutePoint: Codable, Equatable, Identifiable, Sendable {
    // Location fixes have distinct timestamps. Legacy UUID keys are ignored by Codable.
    var id: Date { date }
    var latitude: Double
    var longitude: Double
    var altitude: Double?
    var accuracy: Double
    var date: Date
    var elapsed: Double
    var speed: Double?
    var segment: Int
    var phase: String
    var cumulativeDistanceMeters: Double?
    var verticalAccuracy: Double?
    var coordinate: CLLocationCoordinate2D { .init(latitude: latitude, longitude: longitude) }
    var location: CLLocation {
        CLLocation(coordinate: coordinate, altitude: altitude ?? 0, horizontalAccuracy: accuracy,
                   verticalAccuracy: altitude == nil ? -1 : (verticalAccuracy ?? 10), timestamp: date)
    }
}

struct WorkoutSplit: Codable, Sendable, Equatable, Identifiable {
    var id: Int
    var seconds: Double
}

struct WorkoutPause: Codable, Equatable {
    var start: Date
    var end: Date?
}

struct HeartReading: Codable, Equatable {
    var date: Date
    var bpm: Double
}

// Optional on WorkoutCapture, so journals without elevation totals still decode.
struct RecordedElevation: Codable, Sendable, Equatable {
    var ascentMeters: Double = 0
    var descentMeters: Double? = 0
    var observedDistanceMeters: Double = 0
}

/// Tells lost GPS from standing still, for both recorders. Distance is measured from an anchor
/// that stays put until someone moves a couple of meters, so the anchor's age says nothing about
/// the signal. Only the time since the last usable fix does.
struct RouteSignal {
    /// Longer than this without a usable fix is lost GPS.
    static let silenceLimit: TimeInterval = 15
    private static let speedLimit = 8.0

    enum Fix { case follows, older, lost, jumped }
    private var last: CLLocation?

    mutating func reset() { last = nil }

    /// How a fix continues a route whose distance was last measured at `anchor`.
    mutating func check(_ fix: CLLocation, from anchor: CLLocation) -> Fix {
        let last = last ?? anchor
        let silence = fix.timestamp.timeIntervalSince(last.timestamp)
        guard silence > 0 else { return .older }
        guard silence <= Self.silenceLimit else { return .lost }
        // After a standstill the anchor is old and a sudden jump would look slow from there.
        let start = fix.timestamp.timeIntervalSince(anchor.timestamp) <= Self.silenceLimit ? anchor : last
        guard fix.distance(from: start) / fix.timestamp.timeIntervalSince(start.timestamp) < Self.speedLimit
        else { return .jumped }
        self.last = fix
        return .follows
    }
}

/// One streaming filter for ascent and descent. Only accepted moving route points enter it. A
/// recorder starts a new segment when GPS is lost, so time between points alone isn't a gap.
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
            if lastInput.segment != sample.segment || seconds <= 0 || distance < lastInput.distance {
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
