import Compression
import Foundation

/// Every route point and heart rate reading of one saved workout. It lives in its own file,
/// Application Support/EleRun/workouts/<workout id>, written once when the workout is saved and
/// rewritten only when that workout changes. The journal keeps a `WorkoutSeriesInfo` instead.
struct WorkoutSeries: Equatable, Sendable {
    var points: [RoutePoint] = []
    var heartRate: [HeartReading] = []
}

enum WorkoutSeriesError: Error {
    /// A value that can't be stored: not finite, or far out of range.
    case invalidValue
    /// Not a workout file, or a damaged one.
    case unreadable
    /// Written by a newer version of EleRun.
    case newerFormat
}

/// The precision workout files keep. Values are rounded to these steps when a workout is saved.
enum SeriesPrecision {
    /// 0.1 s: point and reading times, elapsed time.
    static let time = 10.0
    /// 1e-5°: latitude and longitude.
    static let degrees = 100_000.0
    /// 0.1 m: altitude and its vertical accuracy.
    static let altitude = 10.0
    /// 1 m: horizontal accuracy.
    static let accuracy = 1.0
    /// 0.1 m/s.
    static let speed = 10.0
    /// 0.1 m: cumulative distance.
    static let distance = 10.0
    /// Whole beats per minute.
    static let bpm = 1.0

    static func steps(_ value: Double, _ scale: Double) throws -> Int64 {
        let scaled = (value * scale).rounded()
        guard scaled.isFinite, abs(scaled) < 4e18 else { throw WorkoutSeriesError.invalidValue }
        return Int64(scaled)
    }
    static func value(_ steps: Int64, _ scale: Double) -> Double { Double(steps) / scale }
    static func rounded(_ value: Double, _ scale: Double) throws -> Double {
        Self.value(try steps(value, scale), scale)
    }
}

extension WorkoutSeries {
    static let fileMagic = Array("ELWS".utf8)
    /// Version 1: delta-encoded columns (zigzag varints), compressed with LZFSE.
    static let format: UInt16 = 1

    /// This series exactly as its workout file stores it.
    func rounded() throws -> WorkoutSeries {
        typealias P = SeriesPrecision
        let points = try points.map { point in
            RoutePoint(latitude: try P.rounded(point.latitude, P.degrees),
                       longitude: try P.rounded(point.longitude, P.degrees),
                       altitude: try point.altitude.map { try P.rounded($0, P.altitude) },
                       accuracy: try P.rounded(point.accuracy, P.accuracy),
                       date: Date(timeIntervalSinceReferenceDate: try P.rounded(point.date.timeIntervalSinceReferenceDate, P.time)),
                       elapsed: try P.rounded(point.elapsed, P.time),
                       speed: try point.speed.map { try P.rounded($0, P.speed) },
                       segment: point.segment, phase: point.phase,
                       cumulativeDistanceMeters: try point.cumulativeDistanceMeters.map { try P.rounded($0, P.distance) },
                       verticalAccuracy: try point.verticalAccuracy.map { try P.rounded($0, P.altitude) })
        }
        let heartRate = try heartRate.map { reading in
            HeartReading(date: Date(timeIntervalSinceReferenceDate: try P.rounded(reading.date.timeIntervalSinceReferenceDate, P.time)),
                         bpm: try P.rounded(reading.bpm, P.bpm))
        }
        return WorkoutSeries(points: points, heartRate: heartRate)
    }

    /// Same counts as the recorded capture, and every cumulative distance within half a file step.
    func matches(_ capture: WorkoutCapture) -> Bool {
        guard points.count == capture.points.count, heartRate.count == capture.heartRate.count else { return false }
        let tolerance = 0.5 / SeriesPrecision.distance + 1e-9
        for (saved, recorded) in zip(points, capture.points) {
            switch (saved.cumulativeDistanceMeters, recorded.cumulativeDistanceMeters) {
            case (nil, nil): continue
            case let (saved?, recorded?): if abs(saved - recorded) > tolerance { return false }
            default: return false
            }
        }
        return true
    }

    func fileData() throws -> Data {
        CompressedBlob.encode(try payload(), magic: Self.fileMagic, version: Self.format)
    }

    init(fileData: Data) throws {
        self = try Self.parse(try CompressedBlob.decode(fileData, magic: Self.fileMagic, version: Self.format))
    }

    private enum Flag {
        static let altitude: UInt8 = 1
        static let speed: UInt8 = 2
        static let distance: UInt8 = 4
        static let verticalAccuracy: UInt8 = 8
        static let all: UInt8 = 15
    }

    /// Point count, phase titles, one flag byte per point for its optional values, then one
    /// delta-encoded column per field; then reading count, reading times and beats per minute.
    private func payload() throws -> [UInt8] {
        typealias P = SeriesPrecision
        var out = ByteWriter()
        out.count(points.count)
        var phases: [String] = []
        var phaseIndex: [String: Int64] = [:]
        for point in points where phaseIndex[point.phase] == nil {
            phaseIndex[point.phase] = Int64(phases.count)
            phases.append(point.phase)
        }
        out.count(phases.count)
        phases.forEach { out.string($0) }
        for point in points {
            var flags: UInt8 = 0
            if point.altitude != nil { flags |= Flag.altitude }
            if point.speed != nil { flags |= Flag.speed }
            if point.cumulativeDistanceMeters != nil { flags |= Flag.distance }
            if point.verticalAccuracy != nil { flags |= Flag.verticalAccuracy }
            out.bytes.append(flags)
        }
        out.deltas(try points.map { try P.steps($0.date.timeIntervalSinceReferenceDate, P.time) })
        out.deltas(try points.map { try P.steps($0.elapsed, P.time) })
        out.deltas(try points.map { try P.steps($0.latitude, P.degrees) })
        out.deltas(try points.map { try P.steps($0.longitude, P.degrees) })
        out.deltas(try points.map { try P.steps($0.accuracy, P.accuracy) })
        out.deltas(points.map { Int64($0.segment) })
        out.deltas(points.map { phaseIndex[$0.phase] ?? 0 })
        out.deltas(try points.compactMap(\.altitude).map { try P.steps($0, P.altitude) })
        out.deltas(try points.compactMap(\.speed).map { try P.steps($0, P.speed) })
        out.deltas(try points.compactMap(\.cumulativeDistanceMeters).map { try P.steps($0, P.distance) })
        out.deltas(try points.compactMap(\.verticalAccuracy).map { try P.steps($0, P.altitude) })
        out.count(heartRate.count)
        out.deltas(try heartRate.map { try P.steps($0.date.timeIntervalSinceReferenceDate, P.time) })
        out.deltas(try heartRate.map { try P.steps($0.bpm, P.bpm) })
        return out.bytes
    }

    private static func parse(_ bytes: [UInt8]) throws -> WorkoutSeries {
        typealias P = SeriesPrecision
        var input = ByteReader(bytes: bytes)
        let count = try input.count(limit: 1_000_000)
        let phases = try (0..<input.count(limit: count)).map { _ in try input.string(limit: 1024) }
        let flags = try (0..<count).map { _ in try input.byte() }
        guard flags.allSatisfy({ $0 & ~Flag.all == 0 }) else { throw WorkoutSeriesError.unreadable }
        let dates = try input.deltas(count)
        let elapsed = try input.deltas(count)
        let latitudes = try input.deltas(count)
        let longitudes = try input.deltas(count)
        let accuracies = try input.deltas(count)
        let segments = try input.deltas(count)
        let phaseIndexes = try input.deltas(count)
        func present(_ flag: UInt8) -> Int { flags.reduce(0) { $0 + ($1 & flag != 0 ? 1 : 0) } }
        var altitudes = try input.deltas(present(Flag.altitude)).makeIterator()
        var speeds = try input.deltas(present(Flag.speed)).makeIterator()
        var distances = try input.deltas(present(Flag.distance)).makeIterator()
        var verticals = try input.deltas(present(Flag.verticalAccuracy)).makeIterator()
        var points: [RoutePoint] = []
        points.reserveCapacity(count)
        for index in 0..<count {
            let phase = phaseIndexes[index]
            guard phase >= 0, phase < phases.count else { throw WorkoutSeriesError.unreadable }
            let flag = flags[index]
            points.append(RoutePoint(
                latitude: P.value(latitudes[index], P.degrees), longitude: P.value(longitudes[index], P.degrees),
                altitude: flag & Flag.altitude != 0 ? altitudes.next().map { P.value($0, P.altitude) } : nil,
                accuracy: P.value(accuracies[index], P.accuracy),
                date: Date(timeIntervalSinceReferenceDate: P.value(dates[index], P.time)),
                elapsed: P.value(elapsed[index], P.time),
                speed: flag & Flag.speed != 0 ? speeds.next().map { P.value($0, P.speed) } : nil,
                segment: Int(segments[index]), phase: phases[Int(phase)],
                cumulativeDistanceMeters: flag & Flag.distance != 0 ? distances.next().map { P.value($0, P.distance) } : nil,
                verticalAccuracy: flag & Flag.verticalAccuracy != 0 ? verticals.next().map { P.value($0, P.altitude) } : nil))
        }
        let readings = try input.count(limit: 1_000_000)
        let readingDates = try input.deltas(readings)
        let beats = try input.deltas(readings)
        guard input.isAtEnd else { throw WorkoutSeriesError.unreadable }
        let heartRate = (0..<readings).map {
            HeartReading(date: Date(timeIntervalSinceReferenceDate: P.value(readingDates[$0], P.time)),
                         bpm: P.value(beats[$0], P.bpm))
        }
        return WorkoutSeries(points: points, heartRate: heartRate)
    }
}

// MARK: Journal summary

/// What the journal keeps about a workout file: its counts, and every summary that lists, Today,
/// Progress, awards and the plan read, so none of them opens the file. Summaries come from the
/// capture as recorded, before rounding for the file, so they stay exactly as they were.
struct WorkoutSeriesInfo: Codable, Equatable, Sendable {
    /// The workout file's format version.
    var format: Int
    var points: Int
    var heartRates: Int
    var heartRate: HeartRateSummary?
    /// The elevation the plan and hill effort use (outdoor workouts).
    var elevation: ElevationValues?
    /// The elevation workout screens show, when it differs from `elevation`.
    var displayElevation: ElevationValues?
    var mileSplits: [WorkoutSplit]?
    var intervals: RouteIntervalPaces?
    var outline: RouteOutline?
}

struct HeartRateSummary: Codable, Equatable, Sendable {
    var average: Double
    var maximum: Double
    var readings: Int
    var fullCoverage: Bool

    init?(_ heartRate: WorkoutHeartRate) {
        guard let average = heartRate.average, let maximum = heartRate.maximum else { return nil }
        self.average = average
        self.maximum = maximum
        readings = heartRate.count
        fullCoverage = heartRate.hasFullCoverage
    }
}

struct ElevationValues: Codable, Equatable, Sendable {
    var ascent: Double?
    var descent: Double?
    var covered: Double

    init(_ elevation: WorkoutElevation) {
        ascent = elevation.ascent
        descent = elevation.descent
        covered = elevation.coveredDistanceMeters
    }
}

extension WorkoutSeriesInfo {
    init(recorded capture: WorkoutCapture, series: WorkoutSeries) {
        var recorded = capture
        recorded.series = nil
        format = Int(WorkoutSeries.format)
        points = series.points.count
        heartRates = series.heartRate.count
        heartRate = HeartRateSummary(WorkoutHeartRate(capture: recorded))
        if recorded.mode == .outdoor {
            let training = ElevationValues(WorkoutElevation(capture: recorded))
            let display = ElevationValues(WorkoutElevation(capture: recorded, forDisplay: true))
            elevation = training
            displayElevation = display == training ? nil : display
        }
        let miles = recorded.displaySplits(units: .imperial)
        mileSplits = miles.isEmpty ? nil : miles
        let paces = RouteIntervalPaces(points: recorded.points)
        intervals = paces.hasUsablePoints ? paces : nil
        outline = RouteOutline(points: recorded.points)
    }

    /// After new heart rate readings: the reading count and heart rate summary change; the
    /// route summaries stay exactly as recorded.
    func withHeartRate(of capture: WorkoutCapture, series: WorkoutSeries) -> WorkoutSeriesInfo {
        var plain = capture
        plain.series = nil
        plain.points = series.points
        plain.heartRate = series.heartRate
        var info = self
        info.heartRates = series.heartRate.count
        info.heartRate = HeartRateSummary(WorkoutHeartRate(capture: plain))
        return info
    }
}

// MARK: Binary helpers

/// A small envelope: 4-byte magic, UInt16 format version, compression method (0 none, 1 LZFSE
/// from Apple's Compression framework), a reserved byte, then the payload's UInt32 length and
/// CRC-32, all little-endian, then the payload.
enum CompressedBlob {
    private static let headerSize = 16
    private static let largestPayload = 256 << 20

    static func encode(_ payload: [UInt8], magic: [UInt8], version: UInt16) -> Data {
        let compressed = lzfse(payload)
        var data = Data(magic)
        data.appendLittleEndian(version)
        data.append(compressed == nil ? 0 : 1)
        data.append(0)
        data.appendLittleEndian(UInt32(payload.count))
        data.appendLittleEndian(CRC32.checksum(payload))
        data.append(contentsOf: compressed ?? payload)
        return data
    }

    static func decode(_ data: Data, magic: [UInt8], version: UInt16) throws -> [UInt8] {
        let bytes = [UInt8](data)
        guard bytes.count >= headerSize, Array(bytes[0..<4]) == magic else { throw WorkoutSeriesError.unreadable }
        let fileVersion = bytes.littleEndian(UInt16.self, at: 4)
        guard fileVersion >= 1 else { throw WorkoutSeriesError.unreadable }
        guard fileVersion <= version else { throw WorkoutSeriesError.newerFormat }
        let length = Int(bytes.littleEndian(UInt32.self, at: 8))
        guard bytes[7] == 0, length <= largestPayload else { throw WorkoutSeriesError.unreadable }
        let body = bytes[headerSize...]
        let payload: [UInt8]
        switch bytes[6] {
        case 0: payload = Array(body)
        case 1: payload = try unlzfse(body, length: length)
        default: throw WorkoutSeriesError.unreadable
        }
        guard payload.count == length, CRC32.checksum(payload) == bytes.littleEndian(UInt32.self, at: 12) else {
            throw WorkoutSeriesError.unreadable
        }
        return payload
    }

    /// Nil when compressing wouldn't make it smaller.
    private static func lzfse(_ input: [UInt8]) -> [UInt8]? {
        guard !input.isEmpty else { return nil }
        var output = [UInt8](repeating: 0, count: input.count)
        let size = input.withUnsafeBufferPointer { source in
            output.withUnsafeMutableBufferPointer { destination in
                compression_encode_buffer(destination.baseAddress!, destination.count,
                                          source.baseAddress!, source.count, nil, COMPRESSION_LZFSE)
            }
        }
        guard size > 0, size < input.count else { return nil }
        return Array(output.prefix(size))
    }

    private static func unlzfse(_ input: ArraySlice<UInt8>, length: Int) throws -> [UInt8] {
        guard length > 0 else { return [] }
        guard !input.isEmpty else { throw WorkoutSeriesError.unreadable }
        var output = [UInt8](repeating: 0, count: length)
        let size = input.withUnsafeBufferPointer { source in
            output.withUnsafeMutableBufferPointer { destination in
                compression_decode_buffer(destination.baseAddress!, destination.count,
                                          source.baseAddress!, source.count, nil, COMPRESSION_LZFSE)
            }
        }
        guard size == length else { throw WorkoutSeriesError.unreadable }
        return output
    }
}

enum CRC32 {
    private static let table: [UInt32] = (0..<256).map { index in
        var value = UInt32(index)
        for _ in 0..<8 { value = value & 1 != 0 ? 0xEDB8_8320 ^ (value >> 1) : value >> 1 }
        return value
    }

    static func checksum<Bytes: Sequence>(_ bytes: Bytes) -> UInt32 where Bytes.Element == UInt8 {
        var crc: UInt32 = 0xFFFF_FFFF
        for byte in bytes { crc = table[Int((crc ^ UInt32(byte)) & 0xFF)] ^ (crc >> 8) }
        return crc ^ 0xFFFF_FFFF
    }
}

struct ByteWriter {
    var bytes: [UInt8] = []

    mutating func varint(_ value: UInt64) {
        var remaining = value
        while remaining >= 0x80 {
            bytes.append(UInt8(remaining & 0x7F) | 0x80)
            remaining >>= 7
        }
        bytes.append(UInt8(remaining))
    }
    mutating func count(_ value: Int) { varint(UInt64(value)) }
    /// Zigzag, so small negative numbers stay short.
    mutating func signed(_ value: Int64) { varint(UInt64(bitPattern: (value << 1) ^ (value >> 63))) }
    /// Each value as its difference from the one before.
    mutating func deltas(_ values: [Int64]) {
        var previous: Int64 = 0
        for value in values {
            signed(value &- previous)
            previous = value
        }
    }
    mutating func string(_ value: String) {
        let utf8 = Array(value.utf8)
        count(utf8.count)
        bytes += utf8
    }
}

struct ByteReader {
    let bytes: [UInt8]
    var offset = 0
    var isAtEnd: Bool { offset == bytes.count }

    mutating func byte() throws -> UInt8 {
        guard offset < bytes.count else { throw WorkoutSeriesError.unreadable }
        defer { offset += 1 }
        return bytes[offset]
    }
    mutating func varint() throws -> UInt64 {
        var result: UInt64 = 0
        var shift: UInt64 = 0
        while true {
            guard shift < 64 else { throw WorkoutSeriesError.unreadable }
            let next = try byte()
            result |= UInt64(next & 0x7F) << shift
            if next < 0x80 { return result }
            shift += 7
        }
    }
    mutating func count(limit: Int) throws -> Int {
        let value = try varint()
        guard value <= UInt64(limit) else { throw WorkoutSeriesError.unreadable }
        return Int(value)
    }
    mutating func signed() throws -> Int64 {
        let value = try varint()
        return Int64(bitPattern: value >> 1) ^ -Int64(bitPattern: value & 1)
    }
    mutating func deltas(_ count: Int) throws -> [Int64] {
        var values: [Int64] = []
        values.reserveCapacity(count)
        var previous: Int64 = 0
        for _ in 0..<count {
            previous = previous &+ (try signed())
            values.append(previous)
        }
        return values
    }
    mutating func string(limit: Int) throws -> String {
        let length = try count(limit: limit)
        guard offset + length <= bytes.count,
              let value = String(bytes: bytes[offset..<offset + length], encoding: .utf8) else {
            throw WorkoutSeriesError.unreadable
        }
        offset += length
        return value
    }
}

extension Data {
    mutating func appendLittleEndian<Value: FixedWidthInteger>(_ value: Value) {
        Swift.withUnsafeBytes(of: value.littleEndian) { append(contentsOf: $0) }
    }
}

extension Array where Element == UInt8 {
    func littleEndian<Value: FixedWidthInteger>(_ type: Value.Type, at offset: Int) -> Value {
        var value: Value = 0
        for index in 0..<MemoryLayout<Value>.size {
            value |= Value(self[offset + index]) << (8 * index)
        }
        return value
    }
}
