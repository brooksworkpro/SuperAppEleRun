import Foundation

extension WorkoutCapture {
    /// Kilometer timings remain untouched. Miles use distance-boundary interpolation
    /// on the recorded route, never a conversion of a kilometer split's duration.
    func displaySplits(units: RunUnits) -> [WorkoutSplit] {
        if units == .metric { return splits }
        if let series { return series.mileSplits ?? [] }
        var result: [WorkoutSplit] = []
        var distance: Double = 0
        var previous: RoutePoint?
        var lastSplitElapsed: Double = 0
        let length = units.metersPerDistance
        for point in points {
            let before = distance
            if let saved = point.cumulativeDistanceMeters, saved.isFinite, saved >= distance {
                distance = saved
            } else if let previous, point.segment == previous.segment {
                // Legacy journals have no cumulative-distance field. Their accepted
                // route points retain segment breaks, so no gap is bridged here.
                distance += point.location.distance(from: previous.location)
            }
            if let previous, point.segment == previous.segment,
               point.elapsed >= previous.elapsed, distance > before {
                var boundary = Double(result.count + 1) * length
                while before < boundary, boundary <= distance {
                    let fraction = (boundary - before) / (distance - before)
                    let elapsed = previous.elapsed + (point.elapsed - previous.elapsed) * fraction
                    result.append(WorkoutSplit(id: result.count + 1, seconds: max(0, elapsed - lastSplitElapsed)))
                    lastSplitElapsed = elapsed
                    boundary = Double(result.count + 1) * length
                }
            }
            previous = point
        }
        return result
    }
}
