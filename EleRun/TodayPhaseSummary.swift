import SwiftUI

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

    /// Add color to the existing phrases without changing the phase description or grouping.
    @MainActor static func coloredText(_ phases: [WorkoutPhase]) -> AttributedString {
        let source = text(phases)
        guard let pattern = try? NSRegularExpression(pattern: "(?:—|[0-9½]+ (?:min(?: [0-9]+ sec)?|sec)) (warm-up|cool-down|jog|walk)") else {
            return AttributedString(source)
        }
        let string = source as NSString
        var value = AttributedString(), cursor = 0
        for match in pattern.matches(in: source, range: NSRange(location: 0, length: string.length)) {
            value.append(AttributedString(string.substring(with: NSRange(location: cursor, length: match.range.location - cursor))))
            let name = string.substring(with: match.range(at: 1))
            let kind: PhaseKind = name == "jog" ? .jog : name == "walk" ? .walk : name == "warm-up" ? .warmUp : .coolDown
            var phrase = AttributedString(string.substring(with: match.range))
            phrase.foregroundColor = RunStyle.phaseText(kind)
            value.append(phrase)
            cursor = NSMaxRange(match.range)
        }
        value.append(AttributedString(string.substring(from: cursor)))
        return value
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
