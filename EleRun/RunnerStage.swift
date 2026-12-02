import SwiftUI

struct RunnerStage: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    var preview: RunnerReward? = nil
    var pose: String? = nil
    var animated = true
    var colors: [String: UInt32]? = nil
    @State private var visible = false
    @State private var paused = false

    private var loadout: RunnerVault {
        var vault = store.runnerVault
        if let preview {
            vault.equipped[preview.slot.rawValue] = preview.id
            vault.gearColors?[preview.slot.rawValue] = nil
            // Preview ownership is a throwaway value; no step is saved or equipped.
            if let step = RunnerUnlockPath.step(preview.id) {
                for earlier in RunnerUnlockPath.all.prefix(step.number) { vault.record(earlier) }
            } else if !vault.earned.contains(preview.id) { vault.earned.append(preview.id) }
        }
        if let colors {
            vault.gearColors = (vault.gearColors ?? [:]).merging(colors) { _, new in new }
        }
        return vault
    }
    private var animating: Bool { animated && visible && scenePhase == .active && !reduceMotion && !paused }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !animating)) { timeline in
            RunnerAvatar(vault: loadout, phase: animating ? timeline.date.timeIntervalSinceReferenceDate : 0,
                         animated: animating, glow: store.tierJourney.tier.color, pose: pose)
        }
        .onAppear { visible = true }
        .onDisappear { visible = false }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(preview.map { "Runner preview wearing \($0.name)" } ?? "Your runner, wearing your selected cosmetics")
        .accessibilityValue(animating ? "Running illustration" : "Still illustration")
        .accessibilityAction(named: paused ? "Resume animation" : "Pause animation") { paused.toggle() }
    }
}
