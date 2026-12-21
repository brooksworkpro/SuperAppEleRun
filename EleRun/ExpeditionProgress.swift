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

/// Independent, cumulative routes. The clock never produces GPS metres.
enum ExpeditionMeasure: String, CaseIterable, Codable {
    case time, elevation

    var title: String { self == .time ? "Active time" : "GPS gain" }

    func target(_ peak: ExpeditionPeak) -> Double {
        guard self == .time else { return peak.meters }
        let minutes: Double = switch peak {
        case .primrose: 30
        case .arthur: 90
        case .scafell: 180
        case .wyddfa: 300
        case .nevis: 480
        case .fuji: 720
        case .kilimanjaro: 1080
        case .everest: 1440
        }
        return minutes * 60
    }

    func contribution(_ workout: WorkoutRecord) -> Double? {
        guard self == .time else { return ExpeditionProgress.gain(from: workout) }
        // The recorder already subtracts pauses. Edits may reduce credit but
        // typing a longer duration cannot create extra recorded time.
        guard (1...86_400).contains(workout.seconds),
              let active = workout.capture?.recordedSeconds, (1...86_400).contains(active) else { return nil }
        return min(active, workout.seconds)
    }

    func format(_ amount: Double, units: RunUnits) -> String {
        guard self == .time else { return ExpeditionPeak.format(amount, units: units) }
        if amount > 0 && amount < 1 { return "<1 sec" }
        let seconds = Int(amount.rounded(.down))
        let parts = [(seconds / 3600, "hr"), (seconds / 60 % 60, "min"), (seconds % 60, "sec")]
        return seconds == 0 ? "0 sec" : parts.filter { $0.0 > 0 }.map { "\($0.0) \($0.1)" }.joined(separator: " ")
    }

    func label(_ peak: ExpeditionPeak, units: RunUnits) -> String { format(target(peak), units: units) }

    func achievement(_ peak: ExpeditionPeak, units: RunUnits) -> String {
        label(peak, units: units) + (self == .time ? " of active time" : " of elevation gain")
    }
}

struct ExpeditionProgress {
    struct Crossing {
        let id: UUID
        let date: Date
        let workouts: Int
    }
    private let isDemo: Bool
    let measure: ExpeditionMeasure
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

    func goal(_ id: Int?) -> ExpeditionPeak {
        guard let id, let peak = ExpeditionPeak(rawValue: id), reached[peak] == nil else { return focus }
        return peak
    }

    static func gain(from workout: WorkoutRecord) -> Double? {
        guard workout.seconds > 0, workout.seconds <= 86_400,
              let gain = workout.comparableAscent, gain > 0 else { return nil }
        return gain
    }

    init(workouts: [WorkoutRecord], now: Date, isDemo: Bool, measure: ExpeditionMeasure = .elevation) {
        self.measure = measure
        self.isDemo = isDemo
        var sum = 0.0, remainder = 0.0, count = 0
        var milestones: [ExpeditionPeak: Crossing] = [:]
        var checkpoints = ExpeditionStop.route(for: measure)
        var cursor = 0
        if !isDemo {
            var seen = Set<UUID>()
            // Resolve ties consistently after restore, and count each ID just once.
            let entries = workouts.filter { $0.date <= now && $0.seconds > 0 && $0.seconds <= 86_400 }
                .sorted { $0.date == $1.date ? $0.id.uuidString < $1.id.uuidString : $0.date < $1.date }
            for record in entries {
                guard seen.insert(record.id).inserted, let amount = measure.contribution(record) else { continue }
                count += 1
                // Carry fractions across many small climbs without rounding each one.
                let increment = amount - remainder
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

    func fraction(_ peak: ExpeditionPeak) -> Double { min(1, total / measure.target(peak)) }
    func earned(by id: UUID) -> [ExpeditionPeak] {
        ExpeditionPeak.allCases.filter { reached[$0]?.id == id }
    }
    /// Avoid reporting a rounded summit height before the exact crossing.
    func displayedGain(for peak: ExpeditionPeak, units: RunUnits) -> String {
        let formatted = measure.format(total, units: units)
        if total < measure.target(peak), formatted == measure.label(peak, units: units) { return "<\(formatted)" }
        return formatted
    }
    func remaining(_ peak: ExpeditionPeak, units: RunUnits) -> String {
        remaining(to: measure.target(peak), units: units)
    }
    func remaining(to target: Double, units: RunUnits) -> String {
        let left = max(0, target - total)
        return measure.format(measure == .time ? left.rounded(.up) : left, units: units)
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
        guard measure == .elevation, !isDemo, let capture, capture.mode == .outdoor else { return nil }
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

    static let route = route(for: .elevation)

    static func route(for measure: ExpeditionMeasure) -> [Self] {
        var previous = 0.0
        var result: [Self] = []
        for peak in ExpeditionPeak.allCases {
            let leg = measure.target(peak) - previous
            for stage in Stage.allCases {
                result.append(Self(peak: peak, stage: stage,
                    target: previous + (leg * Double(stage.rawValue) / 4).rounded()))
            }
            previous = measure.target(peak)
        }
        return result
    }
}
