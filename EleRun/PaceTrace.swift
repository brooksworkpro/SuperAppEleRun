import Foundation

/// A pace history in active time. Each dot needs a complete 15 seconds of
/// accepted distance in one phase and one unbroken stretch of GPS.
struct PaceTrace {
    static let window = 15.0
    static let span = 60
    let phase: WorkoutPhase
    let current: [Double?]       // metres per second, oldest first
    let previous: [Double?]      // same time into the preceding matching interval
    let speed: Double
    var reference: Double? { previous.last ?? nil }

    var previousLabel: String {
        if phase.isHard { return "Last effort" }
        return phase.resolvedKind == .jog ? "Last jog" : "Last walk"
    }

    /// Use the same rounded values as the two pace labels.
    func difference(units: RunUnits) -> Int? {
        guard let reference else { return nil }
        return Int((units.metersPerDistance / speed).rounded() - (units.metersPerDistance / reference).rounded())
    }

    init?(timeline: SessionTimeline, at elapsed: Double, history: PaceHistory) {
        guard let step = timeline.step(at: elapsed), elapsed <= step.end else { return nil }
        let into = elapsed - step.start
        let current = history.series(step: step, into: into)
        guard let latest = current.last ?? nil, current.dropLast().contains(where: { $0 != nil }) else { return nil }
        speed = latest
        self.current = current
        phase = step.phase
        if let prior = timeline.previousMatch(for: step), prior.duration >= into {
            let other = history.series(step: prior, into: into)
            previous = (other.last ?? nil) == nil ? [] : other
        } else {
            previous = []
        }
    }
}

private extension SessionTimeline {
    func previousMatch(for step: Step) -> Step? {
        steps.prefix(step.id).last {
            $0.phase.resolvedKind == step.phase.resolvedKind && $0.phase.isHard == step.phase.isHard
        }
    }
}

struct PaceHistory {
    private struct Sample {
        let time: Double
        let meters: Double
        let stretch: Int
    }
    private var samples: [Sample] = []

    /// Replay has already broken the route at invalid coordinates, pauses and gaps.
    init(fixes: [WorkoutReplay.Fix]) {
        for fix in fixes {
            append(time: fix.time, meters: fix.meters, connected: fix.connected)
        }
    }

    /// Only visit the two short stretches needed by a focused live display.
    init(points: [RoutePoint], timeline: SessionTimeline, at elapsed: Double, resumed: Date) {
        guard let step = timeline.step(at: elapsed) else { return }
        let into = elapsed - step.start
        let prior = timeline.previousMatch(for: step)
        for interval in [prior, step].compactMap({ $0 }) where interval.duration >= into {
            let end = interval.start + into
            let start = max(interval.start, end - Double(PaceTrace.span) - PaceTrace.window - 15)
            var low = 0, high = points.count
            while low < high {
                let middle = (low + high) / 2
                if points[middle].elapsed < start { low = middle + 1 } else { high = middle }
            }
            var last: RoutePoint?
            for point in points[low...] {
                if point.elapsed > end + 15 || point.elapsed >= interval.end { break }
                if interval.id == step.id && point.date < resumed { continue }
                let connected = last.map { before in
                    let wall = point.date.timeIntervalSince(before.date)
                    return before.segment == point.segment && wall > 0 && wall <= 15
                } ?? false
                append(time: point.elapsed, meters: point.cumulativeDistanceMeters, connected: connected)
                last = point
            }
        }
    }

    private mutating func append(time: Double, meters: Double?, connected: Bool) {
        guard time.isFinite, time >= 0, time > (samples.last?.time ?? -1) else { return }
        let distance = meters ?? .nan
        var stretch = samples.last?.stretch ?? 0
        if let last = samples.last {
            let gap = time - last.time
            let speed = (distance - last.meters) / gap
            if !connected || gap > 15 || !speed.isFinite || speed < 0 || speed >= 8 || last.meters < 0 {
                stretch += 1
            }
        }
        samples.append(Sample(time: time, meters: distance, stretch: stretch))
    }

    /// Interpolate only between accepted fixes. Never extend a line past the last fix.
    private func distance(at time: Double, in step: SessionTimeline.Step) -> Sample? {
        var low = 0, high = samples.count
        while low < high {
            let middle = (low + high) / 2
            if samples[middle].time <= time { low = middle + 1 } else { high = middle }
        }
        guard low > 0 else { return nil }
        let a = samples[low - 1]
        guard a.time >= step.start, a.time < step.end, a.meters.isFinite, a.meters >= 0 else { return nil }
        if time == a.time { return a }
        guard low < samples.count else { return nil }
        let b = samples[low]
        guard b.time < step.end, a.stretch == b.stretch else { return nil }
        let share = (time - a.time) / (b.time - a.time)
        return Sample(time: time, meters: a.meters + (b.meters - a.meters) * share, stretch: a.stretch)
    }

    func series(step: SessionTimeline.Step, into: Double) -> [Double?] {
        let seconds = Int(min(Double(PaceTrace.span), max(0, into - PaceTrace.window)))
        return (0...seconds).reversed().map { offset in
            let end = step.start + into - Double(offset)
            guard let first = distance(at: end - PaceTrace.window, in: step),
                  let last = distance(at: end, in: step), first.stretch == last.stretch else { return nil }
            let speed = (last.meters - first.meters) / PaceTrace.window
            return speed >= 0.3 && speed < 8 ? speed : nil
        }
    }
}
