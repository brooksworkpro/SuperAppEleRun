import SwiftUI
import AudioToolbox
import UIKit

struct RunnerRevealBatch: Identifiable {
    let id = UUID()
    let items: [RunnerReward]
}

struct RunnerUnlockReveal: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let batch: RunnerRevealBatch
    @State private var index = 0
    @State private var revealed = false
    @State private var failure: String?
    private var item: RunnerReward? { batch.items.indices.contains(index) ? batch.items[index] : nil }

    var body: some View {
        NavigationStack {
            ScrollView {
                if let item {
                    VStack(spacing: 22) {
                        heading(item)
                        revealStage(item)
                        itemInfo(item)
                        actions(item)
                    }.padding(.horizontal, 26).padding(.top, 20).padding(.bottom, 30)
                }
            }
            .background(RunStyle.canvas(scheme)).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { AppBackButton() }
                ToolbarItem(placement: .principal) {
                    Text("\(min(index + 1, batch.items.count)) / \(batch.items.count)").font(.caption).monospacedDigit().foregroundStyle(.secondary)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Collect all") { collectAll() }.font(.subheadline)
                }
            }
            .task(id: item?.id) { await performReveal() }
            .alert("Could not save", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
                Button("OK") { failure = nil }
            } message: { Text(failure ?? "") }
        }.interactiveDismissDisabled()
    }

    private func heading(_ item: RunnerReward) -> some View {
        VStack(spacing: 12) {
            Text("COLLECTION EXPANDED").font(.caption2.weight(.medium)).tracking(3).foregroundStyle(item.tier.color)
            Text("Your collection, expanded.").font(.largeTitle.weight(.medium)).tracking(-1.1)
            Text(store.state.isDemo ? "A preview from the sample journey." : "\(item.name) is yours to keep.")
                .font(.subheadline).foregroundStyle(.secondary)
        }.multilineTextAlignment(.center)
    }
    private func revealStage(_ item: RunnerReward) -> some View {
        RunnerStage(preview: item).frame(height: 270)
            .scaleEffect(revealed || reduceMotion ? 1 : 0.98)
            .opacity(revealed || reduceMotion ? 1 : 0)
    }
    private func itemInfo(_ item: RunnerReward) -> some View {
        VStack(spacing: 12) {
            Eyebrow(text: "\(item.tier.numeral) · \(item.tier.title) / \(item.slot.title)")
            Text(item.name).font(.title.weight(.medium)).tracking(-0.8)
            Text(item.unlockRequirements.map { $0.label(units: store.preferences.units) }.joined(separator: " + "))
                .font(.subheadline).foregroundStyle(.secondary)
            Text("Unlocked permanently. No expiry. No purchase.").font(.caption).foregroundStyle(.secondary)
        }.multilineTextAlignment(.center).opacity(revealed ? 1 : 0)
    }
    private func actions(_ item: RunnerReward) -> some View {
        VStack(spacing: 8) {
            PrimaryButton(title: "Equip & \(index + 1 < batch.items.count ? "reveal next" : "continue")") {
                guard store.equipRunnerReward(item) else { failure = store.errorMessage; return }
                advance()
            }
            Button("Keep my look") {
                guard store.acknowledgeRunnerRewards([item.id]) else { failure = store.errorMessage; return }
                advance()
            }.font(.subheadline).foregroundStyle(.secondary).frame(minHeight: 44)
        }
    }
    private func advance() {
        if index + 1 < batch.items.count { index += 1 }
        else { dismiss() }
    }
    private func collectAll() {
        if store.acknowledgeRunnerRewards(batch.items.map(\.id)) { dismiss() }
        else { failure = store.errorMessage }
    }
    private func performReveal() async {
        revealed = false
        guard item != nil else { return }
        do { try await Task.sleep(for: .milliseconds(180)) } catch { return }
        guard !Task.isCancelled else { return }
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.35)) { revealed = true }
        RewardFeedback.play(sound: store.runnerVault.soundEnabled)
    }
}

struct RunnerProgressInfo: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @State private var selected: RunnerReward?
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text("For the long run.").font(.largeTitle.bold())
                Text("Choose from \(RunnerCatalog.all.count) items, plus poses and app color themes. Tap a locked item to see how to earn it.")
                    .font(.subheadline).foregroundStyle(.secondary)
                rules
                if let next = store.nextRunnerUnlock {
                    VStack(alignment: .leading, spacing: 12) {
                        Eyebrow(text: "Your next unlock · step \(next.number)")
                        Text(next.name).font(.headline)
                        SwiftUI.ProgressView(value: Double(min(store.runnerActivity[.workouts], next.activityDays)), total: Double(next.activityDays)).tint(RunStyle.orange)
                        Text("\(store.runnerActivity[.workouts]) / \(next.activityDays) activity days").font(.caption)
                        Text("Earlier steps first. One piece every 3 activity days.").font(.footnote).foregroundStyle(.secondary)
                    }.runCard()
                }
                Toggle("Unlock sounds", isOn: Binding(get: { store.runnerVault.soundEnabled }, set: { value in
                    var vault = store.runnerVault; vault.soundEnabled = value
                    _ = store.saveRunnerVault(vault)
                })).runCard()
                Text("Don’t exercise just to unlock gear. Reduce Motion stops animations.")
                    .font(.footnote).foregroundStyle(.secondary).lineSpacing(4)
            }.padding(24)
        }.background(RunStyle.canvas(scheme)).navigationTitle("How rewards work").navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
            .navigationPage(item: $selected) { RunnerRewardDetail(item: $0) }
    }
    private var rules: some View {
        VStack(alignment: .leading, spacing: 20) {
            rule("Earning levels", "5 XP per activity minute, up to 300 minutes weekly. A saved 10-minute workout adds 25 XP once daily. Weekly check-ins add 40 XP. Higher levels need more XP.")
            rule("One ordered path", "Save a 10-minute walk or run for one daily credit. Every 3 activity days unlocks one option, in order.")
            rule("The final reward", "Custom wheel unlocks last. Distance, speed, and extra same-day workouts don’t skip steps.")
            rule("Your collection", "Fill earlier gaps to use later pieces. Unlocked pieces stay yours. Tiers use moving time or distance, separate from cosmetics.")
        }.runCard()
    }
    private func rule(_ title: String, _ body: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            Text(body).font(.footnote).foregroundStyle(.secondary).lineSpacing(4)
        }
    }
}
