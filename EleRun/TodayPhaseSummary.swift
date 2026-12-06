import Foundation

/// Describes the supplied snapshot without inferring or changing any intervals.
enum TodayPhaseSummary {
    static func text(_ phases: [WorkoutPhase]) -> String {
        var descriptions: [String] = []
        var index = 0
        while index < phases.count {
            let phase = phases[index]
            if index + 1 < phases.count, phase.resolvedKind == .jog,
               phases[index + 1].resolvedKind == .walk {
                let walk = phases[index + 1]
                var count = 1
                while index + count * 2 + 1 < phases.count,
                      matches(phases[index + count * 2], phase),
                      matches(phases[index + count * 2 + 1], walk) { count += 1 }
                if count > 1 {
                    descriptions.append("\(count) × (\(duration(phase.seconds)) jog, \(duration(walk.seconds)) walk)")
                    index += count * 2
                    continue
                }
            }
            descriptions.append("\(duration(phase.seconds)) \(name(phase.resolvedKind))")
            index += 1
        }
        return descriptions.joined(separator: " · ")
    }

    private static func matches(_ left: WorkoutPhase, _ right: WorkoutPhase) -> Bool {
        left.resolvedKind == right.resolvedKind && abs(left.seconds - right.seconds) < 0.001
    }

    private static func duration(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "—" }
        let total = Int(seconds.rounded())
        let minutes = total / 60, remainder = total % 60
        if remainder == 0 { return "\(minutes) min" }
        if remainder == 30 { return "\(minutes > 0 ? String(minutes) : "")½ min" }
        if minutes == 0 { return "\(remainder) sec" }
        return "\(minutes) min \(remainder) sec"
    }

    private static func name(_ kind: PhaseKind) -> String {
        switch kind {
        case .warmUp: "warm-up"
        case .coolDown: "cool-down"
        case .walk: "walk"
        case .jog: "jog"
        }
    }
}
