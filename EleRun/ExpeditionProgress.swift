import Foundation

extension WorkoutRecord {
    /// Shared by the weekly chart and expeditions. A measured flat workout is
    /// zero. Missing coverage stays unknown. Read only the saved summary.
    var comparableAscent: Double? {
        guard let capture, let km = capture.recordedDistanceKM, let saved = completedDistanceKM,
              abs(saved - km) <= km * 0.1 else { return nil }
        let elevation = WorkoutElevation(capture: capture, forDisplay: true)
        return capture.reliableGain(elevation.ascent, covered: elevation.coveredDistanceMeters)
    }
}

private extension WorkoutCapture {
    func reliableGain(_ ascent: Double?, covered: Double) -> Double? {
        guard mode == .outdoor, gaps == 0, distanceMeters.isFinite, distanceMeters > 0,
              covered.isFinite, covered >= distanceMeters * 0.8,
              let ascent, ascent.isFinite, ascent >= 0, ascent <= distanceMeters else { return nil }
        return ascent
    }
}

extension ExpeditionPeak {
    func elevation(_ units: RunUnits) -> String { Self.format(meters, units: units) }
    static func format(_ meters: Double, units: RunUnits) -> String {
        format(meters, imperial: units == .imperial)
    }
}

struct ExpeditionProgress {
    struct Crossing {
        let id: UUID
        let date: Date
        let workouts: Int
    }
    private let isDemo: Bool
    let total: Double
    let climbs: Int
    let reached: [ExpeditionPeak: Crossing]
    let stops: [ExpeditionStop]
    func at(_ peak: ExpeditionPeak) -> [ExpeditionStop] { stops.filter { $0.peak == peak } }
    func equippedLamp(_ id: Int?) -> ExpeditionPeak? {
        guard let id, let peak = ExpeditionPeak(rawValue: id), reached[peak] != nil else { return nil }
        return peak
    }
    var next: ExpeditionPeak? { ExpeditionPeak.allCases.first { reached[$0] == nil } }
    var focus: ExpeditionPeak { next ?? .everest }

    static func gain(from workout: WorkoutRecord) -> Double? {
        guard workout.seconds > 0, workout.seconds <= 86_400,
              let gain = workout.comparableAscent, gain > 0 else { return nil }
        return gain
    }

    init(workouts: [WorkoutRecord], now: Date, isDemo: Bool) {
        self.isDemo = isDemo
        var sum = 0.0, remainder = 0.0, count = 0
        var milestones: [ExpeditionPeak: Crossing] = [:]
        var checkpoints = ExpeditionStop.route
        var cursor = 0
        if !isDemo {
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
                while cursor < checkpoints.count, sum >= checkpoints[cursor].target {
                    let crossing = Crossing(id: record.id, date: record.date, workouts: count)
                    checkpoints[cursor].crossing = crossing
                    if checkpoints[cursor].stage == .summit { milestones[checkpoints[cursor].peak] = crossing }
                    cursor += 1
                }
            }
        }
        total = sum
        climbs = count
        stops = checkpoints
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

extension ExpeditionProgress {
    /// Preview only. Read the recorder's streaming totals in constant time. Never
    /// flush the GPS filter, scan route points or award a crossing before saving.
    func wristExpedition(capture: WorkoutCapture?, units: RunUnits) -> WatchLink.Expedition? {
        guard !isDemo, let capture, capture.mode == .outdoor else { return nil }
        let imperial = units == .imperial
        let live = capture.elevationTotals.flatMap {
            capture.reliableGain($0.ascentMeters, covered: $0.observedDistanceMeters)
        }
        return .snapshot(total: total, live: live, imperial: imperial)
    }
}

/// Three virtual camps evenly divide the gain between successive landmarks.
struct ExpeditionStop: Identifiable {
    enum Stage: Int, CaseIterable {
        case base = 1, ridge, high, summit
        var name: String {
            switch self {
            case .base: "Base camp"
            case .ridge: "Ridgeline"
            case .high: "High camp"
            case .summit: "Virtual summit"
            }
        }
        var symbol: String {
            switch self {
            case .base: "tent.fill"
            case .ridge: "mountain.2.fill"
            case .high: "flag.2.crossed.fill"
            case .summit: "medal.fill"
            }
        }
    }
    let peak: ExpeditionPeak
    let stage: Stage
    let target: Double
    var crossing: ExpeditionProgress.Crossing?
    var id: Int { peak.id * 10 + stage.rawValue }

    static let route: [Self] = {
        var previous = 0.0
        var result: [Self] = []
        for peak in ExpeditionPeak.allCases {
            let leg = peak.meters - previous
            for stage in Stage.allCases {
                result.append(Self(peak: peak, stage: stage,
                    target: previous + (leg * Double(stage.rawValue) / 4).rounded()))
            }
            previous = peak.meters
        }
        return result
    }()
}
