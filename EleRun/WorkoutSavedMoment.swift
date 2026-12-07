import SwiftUI
import UIKit
import AudioToolbox

@MainActor
enum RewardFeedback {
    static func play(sound: Bool) {
        AppHaptics.rewardReveal()
        if sound { AudioServicesPlaySystemSound(1057) }
    }
}

/// The original saved-workout reward timing and acknowledgment, inside the shared summary.
struct WorkoutSummaryRewards: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let unlocks: [RunnerUnlockStep]
    let medals: [RunBadge]
    let levelMessage: String?
    @State private var confirmed = false
    @State private var rewardsVisible = false
    private var hasRewards: Bool { !unlocks.isEmpty || !medals.isEmpty || levelMessage != nil }

    var body: some View {
        VStack(spacing: 0) {
            if rewardsVisible && hasRewards { rewards }
        }.task { await reveal() }
    }

    private var rewards: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Added to your journey").font(RunType.headline)
            ForEach(unlocks) { step in
                HStack(spacing: 12) {
                    if let item = RunnerCatalog.item(step.id) {
                        RunnerStage(preview: item, animated: false).frame(width: 68, height: 76)
                    } else {
                        Image(systemName: step.kind == .pose ? "figure.run" : "circle.lefthalf.filled")
                            .font(.title2).foregroundStyle(RunStyle.orange).frame(width: 40)
                    }
                    Text("Added \(step.name) to your collection.").font(.subheadline)
                }
            }
            ForEach(medals) { medal in
                HStack(spacing: 12) {
                    BadgeEmblem(badge: medal).frame(width: 44, height: 48)
                    Text("You earned \(medal.title).").font(.subheadline)
                }
            }
            if let levelMessage { Text(levelMessage).font(.subheadline).foregroundStyle(.secondary) }
        }.emberCard().transition(.opacity)
    }

    private func reveal() async {
        guard !confirmed else { return }
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.3)) { confirmed = true }
        guard hasRewards else { return }
        do { try await Task.sleep(for: .milliseconds(600)) } catch { return }
        guard !Task.isCancelled else { return }
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.3)) { rewardsVisible = true }
        RewardFeedback.play(sound: store.runnerVault.soundEnabled)
        // Only acknowledge actual newly earned options shown here; old pending items stay available.
        if !unlocks.isEmpty { store.acknowledgeRunnerRewards(unlocks.map(\.id)) }
    }
}
