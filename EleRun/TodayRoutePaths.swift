import SwiftUI

/// Display-only geometry. Source points stay untouched, including gaps and phase titles.
struct TodayRoutePaths {
    struct Run {
        let kind: PhaseKind
        let path: Path
    }
    let runs: [Run]
    let sampledPointCount: Int

    init(points: [RoutePoint], size: CGSize) {
        guard let first = points.first(where: Self.valid) else {
            runs = []; sampledPointCount = 0; return
        }
        let latitudeScale = max(0.01, cos(first.latitude * .pi / 180))
        let positions = points.map { point -> CGPoint? in
            guard Self.valid(point) else { return nil }
            var longitude = point.longitude - first.longitude
            if longitude > 180 { longitude -= 360 }
            if longitude < -180 { longitude += 360 }
            return CGPoint(x: longitude * latitudeScale, y: -point.latitude)
        }
        let ranges = Self.ranges(points: points, positions: positions)
        guard !ranges.isEmpty else { runs = []; sampledPointCount = 0; return }
        let finite = positions.compactMap { $0 }
        let minX = finite.map(\.x).min() ?? 0, maxX = finite.map(\.x).max() ?? 0
        let minY = finite.map(\.y).min() ?? 0, maxY = finite.map(\.y).max() ?? 0
        let scale = min(size.width / max(0.00001, maxX - minX), size.height / max(0.00001, maxY - minY))
        func project(_ point: CGPoint) -> CGPoint {
            CGPoint(x: (point.x - (minX + maxX) / 2) * scale + size.width / 2,
                    y: (point.y - (minY + maxY) / 2) * scale + size.height / 2)
        }
        let selected = Self.sample(positions: positions, ranges: ranges)
        sampledPointCount = selected.count
        var cursor = 0
        runs = ranges.map { range in
            var path = Path()
            if let start = positions[range.start] { path.move(to: project(start)) }
            while cursor < selected.count && selected[cursor] <= range.start { cursor += 1 }
            while cursor < selected.count && selected[cursor] <= range.end {
                if let point = positions[selected[cursor]] { path.addLine(to: project(point)) }
                cursor += 1
            }
            return Run(kind: range.kind, path: path)
        }
    }

    private struct RunRange {
        let start: Int
        var end: Int
        let kind: PhaseKind
        let phase: String
    }
    private static func valid(_ point: RoutePoint) -> Bool {
        point.latitude.isFinite && point.longitude.isFinite && abs(point.latitude) <= 90 && abs(point.longitude) <= 180
    }
    private static func ranges(points: [RoutePoint], positions: [CGPoint?]) -> [RunRange] {
        var result: [RunRange] = []
        for index in points.indices.dropFirst() {
            guard points[index].segment == points[index - 1].segment,
                  positions[index - 1] != nil, positions[index] != nil else { continue }
            let phase = points[index].phase
            if let last = result.last, last.end == index - 1, last.phase == phase {
                result[result.count - 1].end = index
            } else {
                result.append(RunRange(start: index - 1, end: index, kind: points[index].routeKind, phase: phase))
            }
        }
        return result
    }
    private static func sample(positions: [CGPoint?], ranges: [RunRange]) -> [Int] {
        // Endpoints of every drawable run are mandatory, even if many changes exceed 120.
        var selected = Set(ranges.flatMap { [$0.start, $0.end] })
        let valid = positions.enumerated().compactMap { index, point in point.map { (index: index, point: $0) } }
        for axis in [\CGPoint.x, \CGPoint.y] {
            if let low = valid.min(by: { $0.point[keyPath: axis] < $1.point[keyPath: axis] }) { selected.insert(low.index) }
            if let high = valid.max(by: { $0.point[keyPath: axis] < $1.point[keyPath: axis] }) { selected.insert(high.index) }
        }
        let candidates = valid.map(\.index).filter { !selected.contains($0) }
        let budget = min(candidates.count, max(0, 120 - selected.count))
        if budget == 1, let middle = candidates.dropFirst(candidates.count / 2).first { selected.insert(middle) }
        else if budget > 1 {
            for slot in 0..<budget {
                let index = Int((Double(slot) * Double(candidates.count - 1) / Double(budget - 1)).rounded())
                selected.insert(candidates[index])
            }
        }
        return selected.sorted()
    }
}

/// Bounded, theme-independent cache shared by Today and saved history.
/// Equality validates same-ID route edits; array storage is shared, not copied.
@MainActor final class TodayRoutePathCache {
    static let shared = TodayRoutePathCache()
    private final class Entry: NSObject {
        let source: [RoutePoint]
        let geometry: TodayRoutePaths
        init(source: [RoutePoint], geometry: TodayRoutePaths) { self.source = source; self.geometry = geometry }
    }
    private let entries = NSCache<NSString, Entry>()
    private init() { entries.countLimit = 512; entries.totalCostLimit = 16 * 1024 * 1024 }

    func paths(workoutID: UUID, points: [RoutePoint], size: CGSize) -> TodayRoutePaths {
        let key = "\(workoutID.uuidString):\(size.width):\(size.height)" as NSString
        if let entry = entries.object(forKey: key), entry.source == points { return entry.geometry }
        let geometry = TodayRoutePaths(points: points, size: size)
        entries.setObject(Entry(source: points, geometry: geometry), forKey: key,
                          cost: points.count * MemoryLayout<RoutePoint>.stride + geometry.sampledPointCount * 32)
        return geometry
    }
}
