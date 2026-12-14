import SwiftUI

/// Display-only grouping of supplied phases; never changes the plan snapshot.
struct PlanPhaseGroup: Identifiable {
    var id: Int { phases[0].id }
    let phases: [WorkoutPhase]
    var rounds: Int { phases.count / 2 }
    var isPair: Bool { phases.count >= 2 && (PlanPhasePresentation.pairs(phases[0], phases[1]) || isEffortPair) }
    /// A hard interval effort and the easy recovery after it.
    var isEffortPair: Bool { phases.count >= 2 && phases[0].isHard && !phases[1].isHard }
}

enum PlanPhasePresentation {
    static func groups(_ phases: [WorkoutPhase], identicalPairsOnly: Bool = true) -> [PlanPhaseGroup] {
        var result: [PlanPhaseGroup] = []
        var index = 0
        while index < phases.count {
            let first = phases[index]
            if index + 2 < phases.count, effortPair(phases, at: index) {
                // Interval efforts and their recoveries; the last effort stands alone.
                var end = index + 2
                while end + 2 < phases.count, effortPair(phases, at: end),
                      sameTime(phases[end], first), sameTime(phases[end + 1], phases[index + 1]) { end += 2 }
                result.append(PlanPhaseGroup(phases: Array(phases[index..<end])))
                index = end
            } else if index + 1 < phases.count, pairs(first, phases[index + 1]) {
                let walk = phases[index + 1]
                var end = index + 2
                while end + 1 < phases.count, pairs(phases[end], phases[end + 1]) {
                    if identicalPairsOnly && (!sameTime(phases[end], first) || !sameTime(phases[end + 1], walk)) { break }
                    end += 2
                }
                result.append(PlanPhaseGroup(phases: Array(phases[index..<end])))
                index = end
            } else {
                result.append(PlanPhaseGroup(phases: [first]))
                index += 1
            }
        }
        return result
    }

    /// A regular jog followed by a walk.
    static func pairs(_ jog: WorkoutPhase, _ walk: WorkoutPhase) -> Bool {
        jog.resolvedKind == .jog && !jog.isHard && walk.resolvedKind == .walk && !walk.isHard
    }
    /// A hard effort, an easy recovery of the same kind, then another hard effort.
    static func effortPair(_ phases: [WorkoutPhase], at index: Int) -> Bool {
        index + 2 < phases.count && phases[index].isHard && !phases[index + 1].isHard
            && phases[index + 1].resolvedKind == phases[index].resolvedKind && phases[index + 2].isHard
    }

    @MainActor static func summary(_ phases: [WorkoutPhase]) -> AttributedString {
        var result = AttributedString()
        for group in groups(phases, identicalPairsOnly: false) {
            if !result.characters.isEmpty { result.append(AttributedString(" · ")) }
            if group.isEffortPair, let effort = group.phases.first {
                result.append(AttributedString("\(group.rounds) × ("))
                result.append(phrase(effort.seconds, name: name(effort), kind: effort.resolvedKind))
                result.append(AttributedString(", "))
                result.append(phrase(group.phases[1].seconds, name: name(group.phases[1]), kind: group.phases[1].resolvedKind))
                result.append(AttributedString(")"))
            } else if group.isPair {
                let jogs = group.phases.filter { $0.resolvedKind == .jog }
                let walks = group.phases.filter { $0.resolvedKind == .walk }
                let varied = jogs.contains { !sameTime($0, jogs[0]) } || walks.contains { !sameTime($0, walks[0]) }
                result.append(AttributedString("\(group.rounds) × (\(varied ? "about " : "")"))
                result.append(phrase(average(jogs), name: "jog", kind: .jog))
                result.append(AttributedString(", "))
                result.append(phrase(average(walks), name: "walk", kind: .walk))
                result.append(AttributedString(")"))
            } else if let phase = group.phases.first {
                result.append(phrase(phase.seconds, name: name(phase), kind: phase.resolvedKind))
            }
        }
        return result
    }

    static func spokenSummary(_ phases: [WorkoutPhase]) -> String {
        groups(phases, identicalPairsOnly: false).map { group in
            if group.isEffortPair, let effort = group.phases.first {
                return "\(group.rounds) \(group.rounds == 1 ? "round" : "rounds") of a \(spokenDuration(effort.seconds)) \(name(effort)) and a \(spokenDuration(group.phases[1].seconds)) \(name(group.phases[1]))"
            }
            if group.isPair {
                let jogs = group.phases.filter { $0.resolvedKind == .jog }
                let walks = group.phases.filter { $0.resolvedKind == .walk }
                let varied = jogs.contains { !sameTime($0, jogs[0]) } || walks.contains { !sameTime($0, walks[0]) }
                return "\(group.rounds) \(group.rounds == 1 ? "round" : "rounds") of \(varied ? "about " : "")a \(spokenDuration(average(jogs))) jog and a \(spokenDuration(average(walks))) walk"
            }
            guard let phase = group.phases.first else { return "" }
            return "\(spokenDuration(phase.seconds)) \(name(phase))"
        }.joined(separator: ", ")
    }

    static func duration(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "—" }
        let total = Int(seconds.rounded())
        if total % 60 == 0 { return "\(total / 60) min" }
        if total % 60 == 30 { return "\(total >= 60 ? String(total / 60) : "")½ min" }
        return WorkoutRecord.clock(seconds)
    }
    private static func spokenDuration(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "unavailable" }
        let total = Int(seconds.rounded()), minutes = total / 60, remainder = total % 60
        if remainder == 0 { return "\(minutes) minute" }
        if remainder == 30 { return minutes == 0 ? "half minute" : "\(minutes) and a half minute" }
        return minutes == 0 ? "\(remainder) second" : "\(minutes) minute \(remainder) second"
    }
    private static func sameTime(_ left: WorkoutPhase, _ right: WorkoutPhase) -> Bool {
        abs(left.seconds - right.seconds) < 0.001
    }
    private static func average(_ phases: [WorkoutPhase]) -> Double {
        phases.reduce(0) { $0 + $1.seconds } / Double(max(1, phases.count))
    }
    private static func name(_ phase: WorkoutPhase) -> String {
        guard phase.isHard else { return name(phase.resolvedKind) }
        return phase.resolvedKind == .jog ? "hard effort" : "brisk walk"
    }
    private static func name(_ kind: PhaseKind) -> String {
        switch kind {
        case .warmUp: "warm-up"
        case .coolDown: "cool-down"
        case .jog: "easy jog"
        case .walk: "easy walk"
        }
    }
    @MainActor private static func phrase(_ seconds: Double, name: String, kind: PhaseKind) -> AttributedString {
        var value = AttributedString("\(duration(seconds)) \(name)")
        value.foregroundColor = RunStyle.phaseText(kind)
        value.font = .footnote.weight(.semibold)
        return value
    }
}
