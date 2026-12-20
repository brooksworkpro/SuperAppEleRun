import CoreGraphics
import Foundation

/// Replays the original active clock. A later edit to the date, distance or
/// duration of a workout never moves a sensor sample or creates new ones.
struct WorkoutReplay: Identifiable {
    struct Fix {
        let time: Double
        let coordinate: CGPoint
        let meters: Double?
        let kind: PhaseKind
        let connected: Bool
    }

    struct Pulse {
        let time: Double
        let bpm: Double
        let validUntil: Double
        let connected: Bool
    }

    let id: UUID
    let timeline: SessionTimeline
    let fixes: [Fix]
    let pulses: [Pulse]
    let hasRoute: Bool
    let showsGPSDistance: Bool
    private let paceHistory: PaceHistory?

    static func recordedTimeline(_ workout: WorkoutRecord) -> SessionTimeline? {
        guard let recorded = workout.capture?.recordedSeconds, recorded.isFinite, recorded > 0,
              let plan = workout.repeatPlan else { return nil }
        let timeline = SessionTimeline(plan.phases, through: recorded)
        return timeline.duration > 0 ? timeline : nil
    }

    init?(workout: WorkoutRecord, capture: WorkoutCapture) {
        guard let timeline = Self.recordedTimeline(workout) else { return nil }
        id = workout.id
        self.timeline = timeline
        fixes = Self.route(capture, duration: timeline.duration)
        hasRoute = fixes.contains(where: \.connected)
        showsGPSDistance = hasRoute && workout.distanceWasEdited != true && fixes.contains { $0.meters != nil }
        pulses = Self.readings(capture, duration: timeline.duration)
        paceHistory = showsGPSDistance ? PaceHistory(fixes: fixes) : nil
    }

    func paceTrace(at elapsed: Double) -> PaceTrace? {
        guard let paceHistory, let fix = fix(at: elapsed), let step = timeline.step(at: elapsed),
              fix.time >= step.start + PaceTrace.window else { return nil }
        return PaceTrace(timeline: timeline, at: fix.time, history: paceHistory)
    }

    /// Never draw a moving point with a fictional position in a GPS gap.
    func fix(at time: Double) -> Fix? {
        guard let index = Self.latest(fixes, at: time, by: \.time) else { return nil }
        let fix = fixes[index]
        if time == fix.time { return fix }
        if index + 1 < fixes.count { return fixes[index + 1].connected ? fix : nil }
        return time - fix.time <= 15 ? fix : nil
    }

    func pulse(at time: Double) -> Int? {
        guard let index = Self.latest(pulses, at: time, by: \.time) else { return nil }
        let sample = pulses[index]
        guard time < sample.validUntil || time == sample.time else { return nil }
        return Int(sample.bpm.rounded())
    }

    private static func latest<T>(_ values: [T], at time: Double, by key: KeyPath<T, Double>) -> Int? {
        var lo = 0, hi = values.count
        while lo < hi {
            let mid = (lo + hi) / 2
            if values[mid][keyPath: key] <= time { lo = mid + 1 } else { hi = mid }
        }
        return lo > 0 ? lo - 1 : nil
    }

    /// Normalize once to a north-up, aspect-preserving unit square. Keep pauses,
    /// invalid coordinates and sensor interruptions as separate strokes.
    private static func route(_ capture: WorkoutCapture, duration: Double) -> [Fix] {
        guard capture.mode == .outdoor else { return [] }
        var source: [(RoutePoint, CGPoint, Bool)] = []
        var bounds = CGRect.null
        var previous: RoutePoint?
        let intervals = WorkoutHeartRateWindow(capture)?.activeIntervals
        var interval = 0
        for point in capture.points {
            guard point.elapsed.isFinite, point.elapsed >= 0, point.elapsed <= duration,
                  point.elapsed >= (source.last?.0.elapsed ?? 0),
                  point.date.timeIntervalSinceReferenceDate.isFinite,
                  (-90...90).contains(point.latitude), (-180...180).contains(point.longitude) else {
                previous = nil
                continue
            }
            if let intervals {
                while interval < intervals.count && point.date >= intervals[interval].end
                        && intervals[interval].end != capture.finishedAt {
                    previous = nil
                    interval += 1
                }
                guard interval < intervals.count, intervals[interval].contains(point.date) else {
                    previous = nil
                    continue
                }
            }
            let origin = source.first?.0 ?? point
            var longitude = point.longitude - origin.longitude
            if longitude > 180 { longitude -= 360 }
            if longitude < -180 { longitude += 360 }
            let position = CGPoint(x: longitude * max(0.01, cos(origin.latitude * .pi / 180)),
                                   y: origin.latitude - point.latitude)
            bounds = bounds.union(CGRect(origin: position, size: .zero))
            let connected = previous.map { last in
                let gap = point.date.timeIntervalSince(last.date)
                return point.segment == last.segment && gap > 0 && gap <= 15
                    && point.elapsed > last.elapsed && point.elapsed - last.elapsed <= 15
            } ?? false
            source.append((point, position, connected))
            previous = point
        }
        let scale = max(0.00001, bounds.width, bounds.height)
        return source.map { point, position, connected in
            let projected = CGPoint(x: (position.x - bounds.midX) / scale + 0.5,
                                    y: (position.y - bounds.midY) / scale + 0.5)
            let meters = point.cumulativeDistanceMeters.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil }
            return Fix(time: point.elapsed, coordinate: projected, meters: meters,
                       kind: point.routeKind, connected: connected)
        }
    }

    /// Map wall time to active seconds once. Readings expire at the next pause
    /// or after ten seconds and never span an interruption.
    private static func readings(_ capture: WorkoutCapture, duration: Double) -> [Pulse] {
        guard let window = WorkoutHeartRateWindow(capture) else { return [] }
        let intervals = window.activeIntervals
        var offset = 0.0, index = 0
        var result: [Pulse] = []
        for reading in capture.heartRate.sorted(by: { $0.date < $1.date }) {
            guard (30...240).contains(reading.bpm), reading.date >= window.start,
                  reading.date <= window.end else { continue }
            var crossedPause = false
            while index < intervals.count && reading.date >= intervals[index].end
                    && intervals[index].end < window.end {
                offset += intervals[index].duration
                index += 1
                crossedPause = true
            }
            guard index < intervals.count, intervals[index].contains(reading.date) else { continue }
            let interval = intervals[index]
            let time = offset + reading.date.timeIntervalSince(interval.start)
            guard time <= duration, time > (result.last?.time ?? -1) else { continue }
            let until = min(offset + interval.duration, time + LiveHeartRate.readingSpan)
            let connected = !crossedPause && result.last.map { time < $0.validUntil } == true
            result.append(Pulse(time: time, bpm: reading.bpm, validUntil: until, connected: connected))
        }
        return result
    }
}
