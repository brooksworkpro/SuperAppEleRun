import Foundation

struct OfflineRecording: Codable, Sendable {
    let plan: OfflinePlan
    var clock: OfflineClock
    var through: Date
    var points: [RoutePoint] = []
    var readings: [WatchLink.Reading] = []
    var splits: [WorkoutSplit] = []
    var elevation = RecordedElevation()
    var gaps = 0
    /// Asked on the watch for a planned session. Missing when skipped and in older recordings.
    var feeling: WorkoutFeeling?
    var distance: Double { points.last?.cumulativeDistanceMeters ?? 0 }
    var elapsed: Double { min(plan.duration, clock.elapsed(at: through)) }

    init(plan: OfflinePlan, start: Date) {
        var original = plan
        original.clips = [:]
        self.plan = original
        clock = OfflineClock(started: start)
        through = start
    }

    func valid(at now: Date) -> Bool {
        guard plan.isUsable(at: clock.started), clock.valid(through: through),
              through <= now.addingTimeInterval(120), through.timeIntervalSince(clock.started) <= 7 * 86_400,
              elapsed >= 1, elapsed <= 86_400, gaps >= 0, points.count <= 14_400,
              readings.count <= 100_000, plan.outdoor || points.isEmpty,
              elevation.ascentMeters.isFinite, elevation.ascentMeters >= 0,
              elevation.observedDistanceMeters >= 0, elevation.observedDistanceMeters <= distance + 1,
              readings.allSatisfy({ (30...240).contains($0.bpm) && $0.date >= clock.started && $0.date <= through })
        else { return false }
        var previous: RoutePoint?
        for point in points {
            guard point.date >= clock.started, point.date <= through,
                  (-90...90).contains(point.latitude), (-180...180).contains(point.longitude),
                  point.accuracy >= 0, point.accuracy <= 50, point.segment >= 0,
                  point.elapsed >= 0, point.elapsed <= elapsed + 1,
                  let meters = point.cumulativeDistanceMeters, meters >= 0, meters <= elapsed * 8 + 1 else { return false }
            if let previous {
                guard point.date > previous.date, point.segment >= previous.segment, point.elapsed >= previous.elapsed,
                      meters >= (previous.cumulativeDistanceMeters ?? 0) else { return false }
            }
            previous = point
        }
        return true
    }
}

extension OfflineRecording {
    var expedition: WatchLink.Expedition? {
        guard plan.outdoor else { return nil }
        let gain = elevation.ascentMeters
        let usable = distance > 0 && gaps == 0 && elevation.observedDistanceMeters >= 0.8 * distance
            && gain.isFinite && gain >= 0 && gain <= distance
        return .snapshot(total: plan.priorGain, live: usable ? gain : nil, imperial: plan.imperial)
    }
}

extension OfflineRecording {
    /// The filename is enough to decide the destination without opening route
    /// or heart rate data on every foreground sync.
    var savedFilename: String {
        if let owner = plan.owner { return "\(owner).\(plan.id).result" }
        return "\(Int(clock.started.timeIntervalSince1970))-\(plan.id).local"
    }

    static func deliveryID(_ filename: String, to owner: UUID?) -> UUID? {
        let fields = filename.split(separator: ".", omittingEmptySubsequences: false)
        guard let owner, fields.count == 3, fields[0] == owner.uuidString, fields[2] == "result"
        else { return nil }
        return UUID(uuidString: String(fields[1]))
    }
}
