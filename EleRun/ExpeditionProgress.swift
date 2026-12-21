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

extension ExpeditionProgress {
    /// Preview only. Read the recorder's streaming totals in constant time. Never
    /// flush the GPS filter, scan route points or award a crossing before saving.
    func wristExpedition(capture: WorkoutCapture?, units: RunUnits) -> WatchLink.Expedition? {
        guard !isDemo, let capture, capture.mode == .outdoor else { return nil }
        let imperial = units == .imperial
        guard let next else {
            return .init(summit: ExpeditionPeak.everest.id, remainingMeters: 0, liveGain: nil, imperial: imperial)
        }
        let live = capture.elevationTotals.flatMap {
            capture.reliableGain($0.ascentMeters, covered: $0.observedDistanceMeters)
        }
        let estimate = total + (live ?? 0)
        // Hold the highest new flag until the phone confirms the workout.
        let peak = ExpeditionPeak.allCases.last { $0.meters > total && $0.meters <= estimate } ?? next
        return .init(summit: peak.id, remainingMeters: max(0, peak.meters - estimate),
                     liveGain: live, imperial: imperial)
    }
}
