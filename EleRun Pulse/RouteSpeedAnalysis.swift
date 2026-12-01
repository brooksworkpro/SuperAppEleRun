import MapKit
import SwiftUI

// Describes recorded speed, never a prescribed pace or inferred exercise intensity.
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
    var color: Color {
        switch self {
        case .slower: Color(hex: 0x2787D9)
        case .usual: Color(hex: 0x219F75)
        case .faster: Color(hex: 0xE96A24)
        case .unknown: .gray
        }
    }
}

struct RouteSpeedSegment: Identifiable {
    let id: UUID
    let jog: Bool
    let routeSegment: Int
    let band: RouteSpeedBand
    var coordinates: [CLLocationCoordinate2D]
}

struct RouteSpeedAnalysis {
    let segments: [RouteSpeedSegment]
    let hasSpeedComparison: Bool

    init(points: [RoutePoint]) {
        let walkMedian = Self.typicalSpeed(points.filter { $0.phase != "Easy jog" })
        let jogMedian = Self.typicalSpeed(points.filter { $0.phase == "Easy jog" })
        hasSpeedComparison = walkMedian != nil || jogMedian != nil
        var paths: [RouteSpeedSegment] = []
        for (previous, current) in zip(points, points.dropFirst()) {
            // Connect a phase boundary, but never a pause or missing-GPS boundary.
            guard previous.segment == current.segment else { continue }
            let jog = current.phase == "Easy jog"
            let typical = jog ? jogMedian : walkMedian
            let band = Self.band(speed: current.speed, typical: typical)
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

struct RouteSpeedLegend: View {
    let hasSpeedComparison: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 16) { colorKeys }
                VStack(alignment: .leading, spacing: 8) { colorKeys }
            }
            Text("Solid: jog · Dashed: walk, warm-up & cool-down")
                .font(.caption.weight(.medium))
            Text(hasSpeedComparison
                 ? "Compared with your median recorded speed, separately for walks and jogs: usual is within ±20%; blue is slower, orange faster. Gray means too little speed data. This is not an effort rating or a pace target."
                 : "Not enough reliable speed samples to compare this route. Gray shows the recorded path; missing GPS sections are never connected.")
                .font(.caption).foregroundStyle(.secondary)
        }.accessibilityElement(children: .combine)
    }
    @ViewBuilder private var colorKeys: some View {
        ForEach(RouteSpeedBand.allCases) { band in
            Label {
                Text(band.title).font(.caption)
            } icon: {
                Capsule().fill(band.color).frame(width: 16, height: 5)
            }
        }
    }
}
