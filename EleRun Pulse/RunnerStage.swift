import SwiftUI

/// The same lightweight illustration is used in Awards, the wardrobe and reveals.
struct RunnerStage: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var scheme
    var preview: RunnerReward? = nil
    @State private var visible = false
    @State private var paused = false

    private var loadout: RunnerVault {
        var vault = store.runnerVault
        if let preview {
            vault.equipped[preview.slot.rawValue] = preview.id
            if !vault.earned.contains(preview.id) { vault.earned.append(preview.id) }
        }
        return vault
    }
    private var animating: Bool { visible && scenePhase == .active && !reduceMotion && !paused }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !animating)) { timeline in
            let phase = animating ? timeline.date.timeIntervalSinceReferenceDate * 5.8 : 0.65
            RunnerAvatar(vault: loadout, phase: phase, dark: scheme == .dark)
        }
        .onAppear { visible = true }
        .onDisappear { visible = false }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(preview.map { "Runner preview wearing \($0.name)" } ?? "Your runner, wearing your selected cosmetics")
        .accessibilityValue(animating ? "Easy jogging" : "Still illustration")
        .accessibilityAction(named: paused ? "Resume animation" : "Pause animation") { paused.toggle() }
    }
}
