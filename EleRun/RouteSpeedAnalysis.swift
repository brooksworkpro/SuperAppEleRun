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
        case .slower: Color(hex: 0x2787D9)
        case .usual: RoutePalette.walk
        case .faster: RunStyle.orange
        case .unknown: Color.gray.opacity(0.5)
        }
    }
}

enum RoutePalette {
    static let walk = Color.adaptive(dark: 0xD1D1D6, light: 0x48484A)
}

struct RouteSpeedSegment: Identifiable {
    let id: Date
    let jog: Bool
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
        var paths: [RouteSpeedSegment] = []
        var window: [SpeedSample] = []
        var visibleBand: RouteSpeedBand = .unknown
        var candidate: RouteSpeedBand = .unknown
        var candidateSince: Date?
        for (previous, current) in zip(points, points.dropFirst()) {
            let jog = current.phase == "Easy jog"
            let connected = previous.segment == current.segment
            if !connected || (previous.phase == "Easy jog") != jog {
                window.removeAll(keepingCapacity: true)
                visibleBand = .unknown
                candidate = .unknown
                candidateSince = nil
            }
            // Connect phase boundaries for drawing, never pauses or missing-GPS gaps.
            guard connected else { continue }
            if paceMode {
                let seconds = current.date.timeIntervalSince(previous.date)
                if seconds > 0, seconds <= 15, let speed = current.speed,
                   speed.isFinite, speed >= 0, speed < 8 {
                    window.append(SpeedSample(start: previous.date, end: current.date, speed: speed))
                } else {
                    window.removeAll(keepingCapacity: true)
                    visibleBand = .unknown
                    candidateSince = nil
                }
                let cutoff = current.date.addingTimeInterval(-30)
                window.removeAll { $0.end <= cutoff }
                let weighted = window.reduce((time: 0.0, distance: 0.0)) { total, sample in
                    let time = sample.end.timeIntervalSince(max(sample.start, cutoff))
                    return (total.time + time, total.distance + time * sample.speed)
                }
                let speed = weighted.time > 0 ? weighted.distance / weighted.time : nil
                let next = Self.band(speed: speed, typical: jog ? jogMedian : walkMedian)
                if next == visibleBand { candidateSince = nil }
                else if next != candidate || candidateSince == nil {
                    candidate = next
                    candidateSince = previous.date
                }
                if let since = candidateSince, current.date.timeIntervalSince(since) >= 20 {
                    visibleBand = next
                    candidateSince = nil
                }
            }
            let band: RouteSpeedBand = paceMode ? visibleBand : .unknown
            if paths.last?.routeSegment == current.segment,
               paths.last?.jog == jog, paths.last?.band == band {
                paths[paths.count - 1].coordinates.append(current.coordinate)
            } else {
                paths.append(RouteSpeedSegment(id: current.id, jog: jog, routeSegment: current.segment,
                    band: band, coordinates: [previous.coordinate, current.coordinate]))
            }
        }
        segments = paths
    }

    private struct SpeedSample { let start: Date; let end: Date; let speed: Double }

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
struct RouteIntervalPaces {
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

    func pace(jog: Bool, units: RunUnits) -> String {
        let seconds = jog ? jogSeconds : walkSeconds
        let meters = jog ? jogMeters : walkMeters
        guard seconds >= 60, meters >= 0.05 * 1609.344 else { return "—" }
        return units.pace(seconds: seconds, kilometers: meters / 1000)
    }
}
