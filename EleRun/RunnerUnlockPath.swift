import Foundation

/// One activity-day ladder for every visible cosmetic; no distance, speed or streak gates.
struct RunnerUnlockStep: Identifiable {
    enum Kind: Equatable { case piece, pose, theme, wheel }
    let id: String
    let name: String
    let kind: Kind
    let number: Int
    var activityDays: Int { number * 3 }
    var caption: String { "Step \(number) · \(activityDays) activity days" }
}

enum RunnerUnlockPath {
    static let wheelID = "option-color-wheel"
    static let starterIDs: Set<String> = ["suit-core", "accessory-none", "headwear-none", "headwear-band", "eyewear-none", "shoes-core", "effect-none", "finish-stone"]
    static let all: [RunnerUnlockStep] = {
        let pieces = RunnerCatalog.all.filter { !starterIDs.contains($0.id) }
        var groups: [[(String, String, RunnerUnlockStep.Kind)]] = [
            pieces.filter { $0.slot == .shoes }.map { ($0.id, $0.name, .piece) },
            pieces.filter { $0.slot == .finish }.map { ($0.id, $0.name, .piece) },
            pieces.filter { $0.slot == .headwear }.map { ($0.id, $0.name, .piece) },
            pieces.filter { $0.slot == .effect }.map { ($0.id, $0.name, .piece) },
            RunnerPose.all.filter { $0.id != "stride" }.map { ($0.id, $0.name, .pose) },
            pieces.filter { $0.slot == .eyewear }.map { ($0.id, $0.name, .piece) },
            AppColorway.all.filter { $0.id != "Ember" }.map { ($0.id, $0.name, .theme) }
        ]
        var result: [RunnerUnlockStep] = []
        while groups.contains(where: { !$0.isEmpty }) {
            for index in groups.indices where !groups[index].isEmpty {
                let entry = groups[index].removeFirst()
                result.append(.init(id: entry.0, name: entry.1, kind: entry.2, number: result.count + 1))
            }
        }
        result.append(.init(id: wheelID, name: "Custom color wheel", kind: .wheel, number: result.count + 1))
        return result
    }()
    private static let byID = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    static func step(_ id: String) -> RunnerUnlockStep? { byID[id] }
    static func next(in vault: RunnerVault) -> RunnerUnlockStep? { all.first { !vault.hasUnlocked($0.id) } }
    static func caption(_ id: String) -> String { step(id)?.caption ?? "Ready" }
}

extension RunnerVault {
    func hasRecorded(_ step: RunnerUnlockStep) -> Bool {
        switch step.kind {
        case .piece: earned.contains(step.id)
        case .pose: (earnedPoses ?? []).contains(step.id)
        case .theme: (earnedThemes ?? []).contains(step.id)
        case .wheel: (earnedOptions ?? []).contains(step.id)
        }
    }
    func hasUnlocked(_ id: String) -> Bool {
        guard let step = RunnerUnlockPath.step(id) else { return false }
        return RunnerUnlockPath.all.prefix(step.number).allSatisfy { hasRecorded($0) }
    }
    var ownsColorWheel: Bool { hasUnlocked(RunnerUnlockPath.wheelID) }
    mutating func record(_ step: RunnerUnlockStep) {
        switch step.kind {
        case .piece: if !earned.contains(step.id) { earned.append(step.id) }
        case .pose: earnedPoses = Array(Set((earnedPoses ?? []) + [step.id])).sorted()
        case .theme: earnedThemes = Array(Set((earnedThemes ?? []) + [step.id])).sorted()
        case .wheel: earnedOptions = Array(Set((earnedOptions ?? []) + [step.id])).sorted()
        }
    }
}
