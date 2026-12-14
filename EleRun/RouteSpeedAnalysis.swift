import MapKit
import SwiftUI

// Display-only recorded speed, never prescribed pace or exercise intensity.
enum RouteSpeedBand: String, CaseIterable, Identifiable {
    case slower, usual, faster, unknown
    var id: String { rawValue }
    var title: String {
        switch self {
        case .slower: "Slower"
        case .usual: "Usual"
        case .faster: "Faster"
        case .unknown: "No speed"
        }
    }
    @MainActor var color: Color {
        switch self {
        case .slower: RunStyle.paceSlower
        case .usual: RunStyle.paceUsual
        case .faster: RunStyle.orange
        case .unknown: RunStyle.paceUnknown
        }
    }
}

extension RoutePoint {
    /// Presentation uses the exact legacy phase-title resolver, without changing recorded data.
    var routeKind: PhaseKind { WorkoutPhase(id: 0, title: phase, seconds: 0, cue: "").resolvedKind }
}

struct RouteSpeedSegment: Identifiable {
    let id: Date
    let kind: PhaseKind
    var jog: Bool { kind == .jog }
    let routeSegment: Int
    let band: RouteSpeedBand
    var coordinates: [CLLocationCoordinate2D]
}

struct RouteSpeedAnalysis {
    let segments: [RouteSpeedSegment]
    let hasSpeedComparison: Bool

    init(points: [RoutePoint], paceMode: Bool = true) {
        let walkMedian = paceMode ? Self.typicalSpeed(points.filter { $0.phase != "Easy jog" }) : nil
        let jogMedian = paceMode ? Self.typicalSpeed(points.filter { $0.phase == "Easy jog" }) : nil
        hasSpeedComparison = walkMedian != nil || jogMedian != nil
        if paceMode {
            segments = Self.pacePaths(points, jogMedian: jogMedian, walkMedian: walkMedian)
        } else {
            // Intervals still connect phase boundaries, never recorded segment breaks.
            var paths: [RouteSpeedSegment] = []
            for (previous, current) in zip(points, points.dropFirst()) {
                guard previous.segment == current.segment else { continue }
                let kind = current.routeKind
                if paths.last?.routeSegment == current.segment, paths.last?.kind == kind {
                    paths[paths.count - 1].coordinates.append(current.coordinate)
                } else {
                    paths.append(RouteSpeedSegment(id: current.id, kind: kind, routeSegment: current.segment,
                        band: .unknown, coordinates: [previous.coordinate, current.coordinate]))
                }
            }
            segments = paths
        }
    }

    /// Bridge only the short type-switch edge; neither run shares smoothing samples.
    private static func pacePaths(_ points: [RoutePoint], jogMedian: Double?, walkMedian: Double?) -> [RouteSpeedSegment] {
        let runs = paceRuns(points)
        var paths: [RouteSpeedSegment] = []
        for index in runs.indices {
            let run = runs[index]
            let runPaths = paceSegments(run, typical: run.first?.routeKind == .jog ? jogMedian : walkMedian)
            paths.append(contentsOf: runPaths)
            guard index + 1 < runs.count, let last = run.last, let next = runs[index + 1].first,
                  last.segment == next.segment, (last.routeKind == .jog) != (next.routeKind == .jog) else { continue }
            let seconds = next.date.timeIntervalSince(last.date)
            guard seconds > 0, seconds <= 15 else { continue }
            if !runPaths.isEmpty {
                paths[paths.count - 1].coordinates.append(next.coordinate)
            } else {
                paths.append(RouteSpeedSegment(id: last.id, kind: last.routeKind, routeSegment: last.segment,
                    band: .unknown, coordinates: [last.coordinate, next.coordinate]))
            }
        }
        return paths
    }

    private struct SpeedSample { let start: Date; let end: Date; let speed: Double }
    private struct ColorStretch { var start: Int; var end: Int; let band: RouteSpeedBand }

    /// Pace windows and lines belong to one continuous, monotonic run of a single type.
    private static func paceRuns(_ points: [RoutePoint]) -> [[RoutePoint]] {
        var runs: [[RoutePoint]] = []
        for point in points {
            if let previous = runs.last?.last {
                let seconds = point.date.timeIntervalSince(previous.date)
                if previous.segment == point.segment,
                   (previous.phase == "Easy jog") == (point.phase == "Easy jog"),
                   seconds > 0, seconds <= 15 {
                    runs[runs.count - 1].append(point)
                    continue
                }
            }
            runs.append([point])
        }
        return runs
    }

    private static func paceSegments(_ run: [RoutePoint], typical: Double?) -> [RouteSpeedSegment] {
        guard let first = run.first, let last = run.last, run.count > 1 else { return [] }
        let samples = zip(run, run.dropFirst()).compactMap { previous, current -> SpeedSample? in
            guard let speed = current.speed, speed.isFinite, speed >= 0, speed < 8 else { return nil }
            return SpeedSample(start: previous.date, end: current.date, speed: speed)
        }
        let bands: [RouteSpeedBand]
        if last.date.timeIntervalSince(first.date) < 20 {
            let speed = average(samples[...], from: first.date, to: last.date)
            bands = Array(repeating: band(speed: speed, typical: typical), count: run.count)
        } else {
            let smoothed = centeredBands(run, samples: samples, typical: typical)
            bands = sustainedBands(smoothed, points: run)
        }
        var paths: [RouteSpeedSegment] = []
        for index in 1..<run.count {
            let previous = run[index - 1], current = run[index]
            let color = bands[index - 1]
            if paths.last?.band == color {
                paths[paths.count - 1].coordinates.append(current.coordinate)
            } else {
                paths.append(RouteSpeedSegment(id: previous.id, kind: first.routeKind,
                    routeSegment: first.segment, band: color, coordinates: [previous.coordinate, current.coordinate]))
            }
        }
        return paths
    }

    private static func average(_ samples: ArraySlice<SpeedSample>, from start: Date, to end: Date) -> Double? {
        var time = 0.0, distance = 0.0
        for sample in samples {
            let overlap = min(sample.end, end).timeIntervalSince(max(sample.start, start))
            guard overlap > 0 else { continue }
            time += overlap
            distance += overlap * sample.speed
        }
        return time > 0 ? distance / time : nil
    }

    private static func centeredBands(_ run: [RoutePoint], samples: [SpeedSample], typical: Double?) -> [RouteSpeedBand] {
        var left = 0, right = 0
        return run.map { point in
            let start = point.date.addingTimeInterval(-15), end = point.date.addingTimeInterval(15)
            while left < samples.count, samples[left].end <= start { left += 1 }
            right = max(right, left)
            while right < samples.count, samples[right].start < end { right += 1 }
            return band(speed: average(samples[left..<right], from: start, to: end), typical: typical)
        }
    }

    /// Remove short stretches retrospectively, without delaying a retained color boundary.
    private static func sustainedBands(_ bands: [RouteSpeedBand], points: [RoutePoint]) -> [RouteSpeedBand] {
        var stretches: [ColorStretch] = []
        for index in bands.indices where stretches.last?.band != bands[index] {
            if !stretches.isEmpty { stretches[stretches.count - 1].end = index }
            stretches.append(ColorStretch(start: index, end: bands.count - 1, band: bands[index]))
        }
        var index = 0
        while stretches.count > 1, index < stretches.count {
            let stretch = stretches[index]
            let seconds = points[stretch.end].date.timeIntervalSince(points[stretch.start].date)
            if seconds >= 20 { index += 1; continue }
            if index == 0 {
                // A short leading stretch adopts the next color all the way to the run's start.
                stretches[1].start = stretch.start
                stretches.removeFirst()
            } else {
                stretches[index - 1].end = stretch.end
                stretches.remove(at: index)
                if index < stretches.count, stretches[index - 1].band == stretches[index].band {
                    stretches[index - 1].end = stretches[index].end
                    stretches.remove(at: index)
                }
            }
        }
        var result = bands
        for stretch in stretches {
            for index in stretch.start..<stretch.end { result[index] = stretch.band }
        }
        result[result.count - 1] = stretches[stretches.count - 1].band
        return result
    }

    private static func typicalSpeed(_ points: [RoutePoint]) -> Double? {
        let speeds = points.compactMap(\.speed).filter { $0.isFinite && $0 > 0 && $0 < 8 }.sorted()
        guard speeds.count >= 6 else { return nil }
        let middle = speeds.count / 2
        let median = speeds.count.isMultiple(of: 2) ? (speeds[middle - 1] + speeds[middle]) / 2 : speeds[middle]
        return median >= 0.2 ? median : nil
    }

    private static func band(speed: Double?, typical: Double?) -> RouteSpeedBand {
        guard let speed, speed.isFinite, speed >= 0, speed < 8, let typical else { return .unknown }
        if speed < typical * 0.8 { return .slower }
        if speed > typical * 1.2 { return .faster }
        return .usual
    }
}

/// Read-only pace totals from consecutive points of the same type and route segment.
struct RouteIntervalPaces: Codable, Equatable, Sendable {
    private var jogSeconds = 0.0
    private var jogMeters = 0.0
    private var walkSeconds = 0.0
    private var walkMeters = 0.0

    init(points: [RoutePoint]) {
        for (previous, current) in zip(points, points.dropFirst()) {
            let jog = current.phase == "Easy jog"
            let seconds = current.elapsed - previous.elapsed
            let wall = current.date.timeIntervalSince(previous.date)
            guard current.segment == previous.segment,
                  (previous.phase == "Easy jog") == jog,
                  seconds.isFinite, seconds > 0, wall > 0, wall <= 15 else { continue }
            let meters: Double
            if let before = previous.cumulativeDistanceMeters, let after = current.cumulativeDistanceMeters,
               before.isFinite, after.isFinite, after >= before {
                meters = after - before
            } else { meters = current.location.distance(from: previous.location) }
            guard meters.isFinite, meters >= 0 else { continue }
            if jog { jogSeconds += seconds; jogMeters += meters }
            else { walkSeconds += seconds; walkMeters += meters }
        }
    }

    /// A saved workout's totals come from its journal summary.
    init(capture: WorkoutCapture?) {
        if let series = capture?.series { self = series.intervals ?? RouteIntervalPaces(points: []) }
        else { self.init(points: capture?.points ?? []) }
    }

    var hasUsablePoints: Bool { jogMeters > 0 || walkMeters > 0 }

    func pace(jog: Bool, units: RunUnits) -> String {
        let seconds = jog ? jogSeconds : walkSeconds
        let meters = jog ? jogMeters : walkMeters
        guard seconds >= 60, meters >= 0.05 * 1609.344 else { return "—" }
        return units.pace(seconds: seconds, kilometers: meters / 1000)
    }
}
