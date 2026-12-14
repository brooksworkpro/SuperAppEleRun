import SwiftUI

/// What the Today and history thumbnails draw: the route's interval runs, sampled to about 120
/// points. Saved in the journal, so these lists never open a workout file. Coordinates are
/// offsets from the first valid point, in 1e-5°. Source points stay untouched.
struct RouteOutline: Codable, Equatable, Sendable {
    struct Run: Codable, Equatable, Sendable {
        var kind: PhaseKind
        /// Base64 of zigzag-varint deltas: latitude and longitude offsets, point by point.
        var path: String
    }
    /// The first valid point: latitude, longitude.
    var origin: [Int]
    /// Lowest and highest latitude offset, lowest and highest longitude offset of every valid point.
    var bounds: [Int]
    var runs: [Run]

    init?(points: [RoutePoint]) {
        guard let first = points.first(where: Self.valid) else { return nil }
        let latitudeScale = max(0.01, cos(first.latitude * .pi / 180))
        func longitudeOffset(_ point: RoutePoint) -> Double {
            var longitude = point.longitude - first.longitude
            if longitude > 180 { longitude -= 360 }
            if longitude < -180 { longitude += 360 }
            return longitude
        }
        let positions = points.map { point -> CGPoint? in
            guard Self.valid(point) else { return nil }
            return CGPoint(x: longitudeOffset(point) * latitudeScale, y: -point.latitude)
        }
        let ranges = Self.ranges(points: points, positions: positions)
        guard !ranges.isEmpty else { return nil }
        func steps(_ degrees: Double) -> Int { Int((degrees * SeriesPrecision.degrees).rounded()) }
        let originLatitude = steps(first.latitude)
        func offset(_ point: RoutePoint) -> (Int, Int) {
            (steps(point.latitude) - originLatitude, steps(longitudeOffset(point)))
        }
        let offsets = points.filter(Self.valid).map(offset)
        origin = [originLatitude, steps(first.longitude)]
        bounds = [offsets.map(\.0).min() ?? 0, offsets.map(\.0).max() ?? 0,
                  offsets.map(\.1).min() ?? 0, offsets.map(\.1).max() ?? 0]
        let selected = Self.sample(positions: positions, ranges: ranges)
        var cursor = 0
        runs = ranges.map { range in
            var coordinates = [offset(points[range.start])]
            while cursor < selected.count && selected[cursor] <= range.start { cursor += 1 }
            while cursor < selected.count && selected[cursor] <= range.end {
                coordinates.append(offset(points[selected[cursor]]))
                cursor += 1
            }
            return Run(kind: range.kind, path: Self.encode(coordinates))
        }
    }

    func coordinates(_ run: Run) -> [(latitude: Int, longitude: Int)] {
        guard let data = Data(base64Encoded: run.path) else { return [] }
        var reader = ByteReader(bytes: [UInt8](data))
        var result: [(Int, Int)] = []
        var latitude: Int64 = 0, longitude: Int64 = 0
        while !reader.isAtEnd {
            guard let deltaLatitude = try? reader.signed(), let deltaLongitude = try? reader.signed() else { return [] }
            latitude = latitude &+ deltaLatitude
            longitude = longitude &+ deltaLongitude
            result.append((Int(latitude), Int(longitude)))
        }
        return result
    }

    private static func encode(_ coordinates: [(Int, Int)]) -> String {
        var writer = ByteWriter()
        var previous = (0, 0)
        for coordinate in coordinates {
            writer.signed(Int64(coordinate.0 - previous.0))
            writer.signed(Int64(coordinate.1 - previous.1))
            previous = coordinate
        }
        return Data(writer.bytes).base64EncodedString()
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

/// Display-only geometry, projected from a route outline.
struct TodayRoutePaths {
    struct Run {
        let kind: PhaseKind
        let path: Path
    }
    let runs: [Run]
    let sampledPointCount: Int

    init(outline: RouteOutline?, size: CGSize) {
        guard let outline, outline.origin.count == 2, outline.bounds.count == 4, !outline.runs.isEmpty else {
            runs = []; sampledPointCount = 0; return
        }
        let unit = SeriesPrecision.degrees
        let originLatitude = Double(outline.origin[0]) / unit
        let latitudeScale = max(0.01, cos(originLatitude * .pi / 180))
        func position(_ coordinate: (latitude: Int, longitude: Int)) -> CGPoint {
            CGPoint(x: Double(coordinate.longitude) / unit * latitudeScale,
                    y: -(originLatitude + Double(coordinate.latitude) / unit))
        }
        let minX = Double(outline.bounds[2]) / unit * latitudeScale, maxX = Double(outline.bounds[3]) / unit * latitudeScale
        let minY = -(originLatitude + Double(outline.bounds[1]) / unit), maxY = -(originLatitude + Double(outline.bounds[0]) / unit)
        let scale = min(size.width / max(0.00001, maxX - minX), size.height / max(0.00001, maxY - minY))
        func project(_ point: CGPoint) -> CGPoint {
            CGPoint(x: (point.x - (minX + maxX) / 2) * scale + size.width / 2,
                    y: (point.y - (minY + maxY) / 2) * scale + size.height / 2)
        }
        var count = 0
        runs = outline.runs.map { run in
            var path = Path()
            for (index, coordinate) in outline.coordinates(run).enumerated() {
                let point = project(position(coordinate))
                if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
                count += 1
            }
            return Run(kind: run.kind, path: path)
        }
        sampledPointCount = count
    }
}

/// Bounded, theme-independent cache shared by Today and saved history.
/// Equality validates same-ID route edits; array storage is shared, not copied.
@MainActor final class TodayRoutePathCache {
    static let shared = TodayRoutePathCache()
    /// A saved workout's outline from the journal, or the points of one not yet in a workout file.
    private enum Source: Equatable {
        case outline(RouteOutline?)
        case points([RoutePoint])
    }
    private final class Entry: NSObject {
        let source: Source
        let geometry: TodayRoutePaths
        init(source: Source, geometry: TodayRoutePaths) { self.source = source; self.geometry = geometry }
    }
    private let entries = NSCache<NSString, Entry>()
    private init() { entries.countLimit = 512; entries.totalCostLimit = 16 * 1024 * 1024 }

    func paths(workoutID: UUID, capture: WorkoutCapture?, size: CGSize) -> TodayRoutePaths {
        let key = "\(workoutID.uuidString):\(size.width):\(size.height)" as NSString
        let source: Source = capture?.series.map { .outline($0.outline) } ?? .points(capture?.points ?? [])
        if let entry = entries.object(forKey: key), entry.source == source { return entry.geometry }
        let outline: RouteOutline?
        var cost = 0
        switch source {
        case .outline(let saved): outline = saved
        case .points(let points):
            outline = RouteOutline(points: points)
            cost = points.count * MemoryLayout<RoutePoint>.stride
        }
        let geometry = TodayRoutePaths(outline: outline, size: size)
        entries.setObject(Entry(source: source, geometry: geometry), forKey: key, cost: cost + geometry.sampledPointCount * 32)
        return geometry
    }
}
