import Foundation

extension WorkoutRecord {
    /// Shared by the weekly chart and expeditions. A measured flat workout is
    /// zero. Missing coverage stays unknown. Read only the saved summary.
    var comparableAscent: Double? {
        guard let capture, capture.mode == .outdoor, capture.gaps == 0,
              let km = capture.recordedDistanceKM, let saved = completedDistanceKM,
              abs(saved - km) <= km * 0.1 else { return nil }
        let elevation = WorkoutElevation(capture: capture, forDisplay: true)
        guard elevation.coveredDistanceMeters.isFinite,
              elevation.coveredDistanceMeters >= capture.distanceMeters * 0.8,
              let ascent = elevation.ascent, ascent.isFinite,
              ascent >= 0, ascent <= capture.distanceMeters else { return nil }
        return ascent
    }
}

/// Published summit elevations, rounded to metres (sources in the design notes).
/// One lifetime total advances every landmark. Never spend metres at a summit.
enum ExpeditionPeak: Int, CaseIterable, Identifiable, Sendable {
    case primrose = 63, arthur = 251, scafell = 978, wyddfa = 1085
    case nevis = 1345, fuji = 3776, kilimanjaro = 5895, everest = 8849

    var id: Int { rawValue }
    var meters: Double { Double(rawValue) }
    var name: String {
        switch self {
        case .primrose: "Primrose Hill"
        case .arthur: "Arthur’s Seat"
        case .scafell: "Scafell Pike"
        case .wyddfa: "Yr Wyddfa"
        case .nevis: "Ben Nevis"
        case .fuji: "Mount Fuji"
        case .kilimanjaro: "Kilimanjaro"
        case .everest: "Mount Everest"
        }
    }
    var location: String {
        switch self {
        case .primrose: "London, England"
        case .arthur: "Edinburgh, Scotland"
        case .scafell: "Lake District, England"
        case .wyddfa: "Eryri, Wales"
        case .nevis: "Highlands, Scotland"
        case .fuji: "Honshu, Japan"
        case .kilimanjaro: "Tanzania"
        case .everest: "Himalayas, Nepal & China"
        }
    }
    var position: Int { (Self.allCases.firstIndex(of: self) ?? 0) + 1 }
    func elevation(_ units: RunUnits) -> String { Self.format(meters, units: units) }
    static func format(_ meters: Double, units: RunUnits) -> String {
        let value = meters * units.elevationScale
        let unit = units == .metric ? "m" : "ft"
        if value > 0 && value < 1 { return "<1 \(unit)" }
        return "\(value.rounded().formatted(.number.precision(.fractionLength(0)))) \(unit)"
    }
}

struct ExpeditionProgress {
    struct Crossing {
        let id: UUID
        let date: Date
        let workouts: Int
    }
    let total: Double
    let climbs: Int
    let reached: [ExpeditionPeak: Crossing]
    var next: ExpeditionPeak? { ExpeditionPeak.allCases.first { reached[$0] == nil } }
    var focus: ExpeditionPeak { next ?? .everest }

    static func gain(from workout: WorkoutRecord) -> Double? {
        guard workout.seconds > 0, workout.seconds <= 86_400,
              let gain = workout.comparableAscent, gain > 0 else { return nil }
        return gain
    }

    init(workouts: [WorkoutRecord], now: Date, isDemo: Bool) {
        var sum = 0.0, remainder = 0.0, count = 0
        var milestones: [ExpeditionPeak: Crossing] = [:]
        if !isDemo {
            let peaks = ExpeditionPeak.allCases
            var seen = Set<UUID>()
            // Resolve ties consistently after restore, and count each ID just once.
            let entries = workouts.filter { $0.date <= now && $0.seconds > 0 && $0.seconds <= 86_400 }
                .sorted { $0.date == $1.date ? $0.id.uuidString < $1.id.uuidString : $0.date < $1.date }
            for record in entries {
                guard seen.insert(record.id).inserted, let ascent = Self.gain(from: record) else { continue }
                count += 1
                // Carry fractional metres across many small climbs without rounding each one.
                let increment = ascent - remainder
                let updated = sum + increment
                remainder = (updated - sum) - increment
                sum = updated
                while milestones.count < peaks.count, sum >= peaks[milestones.count].meters {
                    let peak = peaks[milestones.count]
                    milestones[peak] = Crossing(id: record.id, date: record.date, workouts: count)
                }
            }
        }
        total = sum
        climbs = count
        reached = milestones
    }

    func fraction(_ peak: ExpeditionPeak) -> Double { min(1, total / peak.meters) }
    func earned(by id: UUID) -> [ExpeditionPeak] {
        ExpeditionPeak.allCases.filter { reached[$0]?.id == id }
    }
    /// Avoid reporting a rounded summit height before the exact crossing.
    func displayedGain(for peak: ExpeditionPeak, units: RunUnits) -> String {
        let formatted = ExpeditionPeak.format(total, units: units)
        if total < peak.meters, formatted == peak.elevation(units) { return "<\(formatted)" }
        return formatted
    }
    func remaining(_ peak: ExpeditionPeak, units: RunUnits) -> String {
        ExpeditionPeak.format(max(0, peak.meters - total), units: units)
    }
    func status(_ peak: ExpeditionPeak, units: RunUnits) -> String {
        if reached[peak] != nil { return "Virtual summit reached" }
        return "\(remaining(peak, units: units)) to go"
    }
}
