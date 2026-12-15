import SwiftUI

/// Describes the supplied snapshot without inferring or changing any intervals.
enum TodayPhaseSummary {
    static func text(_ phases: [WorkoutPhase]) -> String {
        var descriptions: [String] = []
        var index = 0
        while index < phases.count {
            let phase = phases[index]
            if PlanPhasePresentation.effortPair(phases, at: index) {
                // Interval efforts and their recoveries; the last effort stands alone.
                let recovery = phases[index + 1]
                var count = 1
                while PlanPhasePresentation.effortPair(phases, at: index + count * 2),
                      matches(phases[index + count * 2], phase), matches(phases[index + count * 2 + 1], recovery) { count += 1 }
                descriptions.append("\(count) × (\(duration(phase.seconds)) \(name(phase)), \(duration(recovery.seconds)) \(name(recovery, interval: true)))")
                index += count * 2
                continue
            }
            if index + 1 < phases.count, PlanPhasePresentation.pairs(phase, phases[index + 1]) {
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
            descriptions.append("\(duration(phase.seconds)) \(name(phase))")
            index += 1
        }
        return descriptions.joined(separator: " · ")
    }

    /// Add color to the existing phrases without changing the phase description or grouping.
    @MainActor static func coloredText(_ phases: [WorkoutPhase], onGlass: Bool = false) -> AttributedString {
        let source = text(phases)
        guard let pattern = try? NSRegularExpression(pattern: "(?:—|[0-9½]+ (?:min(?: [0-9]+ sec)?|sec)) (warm-up|cool-down|hard effort|brisk walk|easy jog|jog|walk)") else {
            return AttributedString(source)
        }
        let string = source as NSString
        var value = AttributedString(), cursor = 0
        for match in pattern.matches(in: source, range: NSRange(location: 0, length: string.length)) {
            value.append(AttributedString(string.substring(with: NSRange(location: cursor, length: match.range.location - cursor))))
            let name = string.substring(with: match.range(at: 1))
            let kind: PhaseKind = name.hasSuffix("jog") || name == "hard effort" ? .jog
                : name.hasSuffix("walk") ? .walk : name == "warm-up" ? .warmUp : .coolDown
            var phrase = AttributedString(string.substring(with: match.range))
            let color = RunStyle.phaseText(kind)
            phrase.foregroundColor = onGlass ? RunStyle.onGlass(color) : color
            value.append(phrase)
            cursor = NSMaxRange(match.range)
        }
        value.append(AttributedString(string.substring(from: cursor)))
        return value
    }

    private static func matches(_ left: WorkoutPhase, _ right: WorkoutPhase) -> Bool {
        left.resolvedKind == right.resolvedKind && left.isHard == right.isHard && abs(left.seconds - right.seconds) < 0.001
    }

    private static func name(_ phase: WorkoutPhase, interval: Bool = false) -> String {
        if phase.isHard { return phase.resolvedKind == .jog ? "hard effort" : "brisk walk" }
        return interval && phase.resolvedKind == .jog ? "easy jog" : name(phase.resolvedKind)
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
