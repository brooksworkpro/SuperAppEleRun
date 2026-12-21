import Foundation

extension TrainingPlan {
    /// The saved intervals are authoritative, including older forced-walk plans.
    var workoutKind: WorkoutKind { jogSeconds > 0 ? .walkRun : .walk }
}

extension WorkoutRecord {
    /// Reuse an actual saved structure, never reconstruct intervals from stage numbers,
    /// a user-edited title, effort or distance. Legacy entries can open the normal chooser.
    var repeatPlan: TrainingPlan? {
        guard var plan = training?.plan,
              !plan.phases.isEmpty,
              Set(plan.phases.map(\.id)).count == plan.phases.count,
              plan.phases.allSatisfy({ $0.seconds.isFinite && $0.seconds > 0 }),
              plan.totalSeconds.isFinite, plan.totalSeconds > 0 else { return nil }
        plan.reason = "Repeating your saved workout with the same intervals and timings. This is a new, separate session."
        // A repeat is not another automatic progression increase.
        plan.adjustment = .hold
        let kind = plan.workoutKind
        plan.configuration?.kind = kind
        return plan
    }
}

/// Opt-in and kept in memory only. Compare active time at the same distance.
/// Match two points on each route to reject turns and opposite directions.
struct RouteGhost: Identifiable {
    let id: UUID
    private let track: [RoutePoint]
    let distance: Double

    enum Reading: Equatable {
        case matching, offCourse, waiting, pastEnd
        case gap(Int)

        var label: String {
            switch self {
            case .matching: "Matching your start"
            case .offCourse: "Route doesn’t match"
            case .waiting: "Waiting for reliable GPS"
            case .pastEnd: "Past the saved route"
            case .gap(0): "Even with last time"
            case .gap(let seconds): "\(WorkoutRecord.clock(Double(abs(seconds)))) \(seconds < 0 ? "ahead" : "behind")"
            }
        }
    }

    init?(workout: WorkoutRecord, capture: WorkoutCapture) {
        guard workout.distanceWasEdited != true, workout.repeatPlan != nil, capture.mode == .outdoor,
              let recorded = capture.recordedSeconds, recorded > 0, recorded.isFinite,
              abs(recorded - workout.seconds) < 1, let first = capture.points.first,
              let last = capture.points.last, let meters = last.cumulativeDistanceMeters, meters >= 60,
              abs(meters - capture.distanceMeters) <= 1,
              abs((workout.completedDistanceKM ?? 0) * 1000 - meters) <= 1,
              (first.cumulativeDistanceMeters ?? .infinity) <= 5, first.elapsed <= 30, Fix(first) != nil else { return nil }
        var prior = -1.0, time = -1.0
        for point in capture.points {
            guard let d = point.cumulativeDistanceMeters, d.isFinite, d >= 0, d >= prior,
                  point.elapsed >= 0, point.elapsed >= time, point.elapsed <= recorded + 1,
                  (-90...90).contains(point.latitude), (-180...180).contains(point.longitude) else { return nil }
            prior = d
            time = point.elapsed
        }
        id = workout.id
        track = capture.points
        distance = meters
    }

    private struct Fix {
        var lat: Double
        var lon: Double
        var elapsed: Double
        var segment: Int

        init?(_ p: RoutePoint) {
            guard (0...20).contains(p.accuracy), p.elapsed.isFinite, p.elapsed >= 0,
                  (-90...90).contains(p.latitude), (-180...180).contains(p.longitude) else { return nil }
            lat = p.latitude
            lon = p.longitude
            elapsed = p.elapsed
            segment = p.segment
        }
        func offset(to other: Fix) -> (x: Double, y: Double) {
            let dx = (other.lon - lon).remainder(dividingBy: 360) * cos(lat * .pi / 180)
            return (dx * 111_195, (other.lat - lat) * 111_195)
        }
        func within(_ meters: Double, of other: Fix) -> Bool {
            let v = offset(to: other)
            return hypot(v.x, v.y) <= meters
        }
    }

    /// Binary search for an anchor and validate the short stretch ahead of it.
    private static func fix(_ points: [RoutePoint], at meters: Double, through limit: Double? = nil) -> Fix? {
        var lo = 0, hi = points.count
        while lo < hi {
            let mid = (lo + hi) / 2
            guard let m = points[mid].cumulativeDistanceMeters, m.isFinite else { return nil }
            if m < meters { lo = mid + 1 } else { hi = mid }
        }
        guard lo < points.count, let end = Fix(points[lo]), let b = points[lo].cumulativeDistanceMeters else { return nil }
        if let limit {
            var index = lo
            var previous = end
            var distance = b
            while distance < limit {
                index += 1
                guard index < points.count, let fix = Fix(points[index]), fix.segment == previous.segment,
                      let next = points[index].cumulativeDistanceMeters, next >= distance,
                      fix.elapsed > previous.elapsed, fix.elapsed - previous.elapsed <= 15,
                      next - distance <= 8 * (fix.elapsed - previous.elapsed) + 1 else { return nil }
                previous = fix
                distance = next
            }
        }
        if meters == b { return end }
        guard lo > 0, var start = Fix(points[lo - 1]), let a = points[lo - 1].cumulativeDistanceMeters,
              a <= meters, b > a, start.segment == end.segment, end.elapsed > start.elapsed,
              end.elapsed - start.elapsed <= 15, b - a <= 8 * (end.elapsed - start.elapsed) + 1 else { return nil }
        let t = (meters - a) / (b - a)
        start.lat += t * (end.lat - start.lat)
        start.lon += t * (end.lon - start.lon).remainder(dividingBy: 360)
        start.elapsed += t * (end.elapsed - start.elapsed)
        return start
    }

    func reading(_ live: WorkoutCapture?, at date: Date) -> Reading {
        guard let live, live.mode == .outdoor, let first = live.points.first, let latest = live.points.last else { return .waiting }
        guard first.elapsed <= 30, let origin = Fix(first) else { return .offCourse }
        guard let meters = latest.cumulativeDistanceMeters, meters.isFinite, meters >= 0,
              (0...8).contains(date.timeIntervalSince(latest.date)), let here = Fix(latest),
              let start = track.first.flatMap(Fix.init) else { return .waiting }
        if let pause = live.pauses.last, pause.end.map({ $0 >= latest.date }) ?? true { return .waiting }
        guard origin.within(30, of: start) else { return .offCourse }
        if meters < 35 { return .matching }
        if meters > distance { return .pastEnd }
        guard let there = Self.fix(track, at: meters),
              let prior = Self.fix(track, at: meters - 25, through: meters), prior.segment == there.segment,
              let behind = Self.fix(live.points, at: meters - 25, through: meters), behind.segment == here.segment,
              here.elapsed - behind.elapsed <= 45, there.elapsed - prior.elapsed <= 45 else { return .waiting }
        guard here.within(22, of: there), behind.within(22, of: prior) else { return .offCourse }
        let a = behind.offset(to: here), b = prior.offset(to: there)
        let lengths = hypot(a.x, a.y) * hypot(b.x, b.y)
        guard lengths >= 100 else { return .matching }
        guard (a.x * b.x + a.y * b.y) / lengths >= 0.55 else { return .offCourse }
        let delta = here.elapsed - there.elapsed
        guard abs(delta) < 86_400 else { return .waiting }
        return .gap(Int(delta.rounded()))
    }
}
