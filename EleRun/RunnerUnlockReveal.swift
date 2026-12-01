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
                ToolbarItem(placement: .topBarLeading) {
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
            Text("Earned. Not given.").font(.largeTitle.weight(.medium)).tracking(-1.1)
            Text(store.state.isDemo ? "A preview earned by the sample journey." : "You showed up. This is yours.")
                .font(.subheadline).foregroundStyle(.secondary)
        }.multilineTextAlignment(.center)
    }
    private func revealStage(_ item: RunnerReward) -> some View {
        RunnerStage(preview: item).frame(height: 270)
            .scaleEffect(revealed || reduceMotion ? 1 : 0.94)
            .opacity(revealed || reduceMotion ? 1 : 0)
            .overlay(alignment: .bottom) {
                Rectangle().fill(LinearGradient(colors: [.clear, item.tier.color.opacity(0.65), .clear], startPoint: .leading, endPoint: .trailing))
                    .frame(height: 1).scaleEffect(x: revealed ? 1 : 0.1)
            }
    }
    private func itemInfo(_ item: RunnerReward) -> some View {
        VStack(spacing: 12) {
            Eyebrow(text: "\(item.tier.numeral) · \(item.tier.title) / \(item.slot.title)")
            Text(item.name).font(.title.weight(.medium)).tracking(-0.8)
            Text(item.requirements.map { $0.label(units: store.preferences.units) }.joined(separator: " + "))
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
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.75)) { revealed = true }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        if store.runnerVault.soundEnabled { AudioServicesPlaySystemSound(1057) }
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
                if let next = store.nextRunnerReward {
                    Button { selected = next } label: {
                        VStack(alignment: .leading, spacing: 12) {
                            Eyebrow(text: store.runnerVault.trackedID == next.id ? "Your tracked unlock" : "Your next unlock")
                            Text(next.name).font(.headline)
                            RunnerProgressRows(item: next, activity: store.runnerActivity)
                        }.runCard()
                    }.buttonStyle(.plain)
                }
                Toggle("Unlock sounds", isOn: Binding(get: { store.runnerVault.soundEnabled }, set: { value in
                    var vault = store.runnerVault; vault.soundEnabled = value
                    _ = store.saveRunnerVault(vault)
                })).runCard()
                Text("These are cosmetic milestones, not training prescriptions. Respect symptoms, rest when you need to, and never change your exercise just to unlock something. Reduce Motion turns off the running animation.")
                    .font(.footnote).foregroundStyle(.secondary).lineSpacing(4)
            }.padding(24)
        }.background(RunStyle.canvas(scheme)).navigationTitle("How rewards work").navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
            .sheet(item: $selected) { RunnerRewardDetail(item: $0) }
    }
    private var rules: some View {
        VStack(alignment: .leading, spacing: 20) {
            rule("Earning levels", "Each level needs more experience points (XP) than the last. Earn 5 XP per activity minute, counting up to 300 minutes per calendar week; 25 XP for a saved activity of at least 10 minutes once per day; and 40 XP for a weekly check-in. These are app rewards, not health scores.")
            rule("A smaller collection", "Saved walks and runs of at least 10 minutes earn one cosmetic workout credit per local date. All qualifying entered distance counts. Some pieces need active weeks, months or a best streak of two-day weeks; every requirement is shown in the preview.")
            rule("Your own pace", "Some items unlock after your first few workouts. Others require many months of activity. Poses and app themes unlock at the levels shown in their previews; Victory requires a saved workout of at least \(store.preferences.units.milestoneDistance(5)).")
            rule("Yours to keep", "Once earned, a cosmetic, pose or theme stays unlocked, even after journal edits or time off. Your earlier earned pieces are kept separately. Spark-to-Solar tiers use saved moving time or distance, whichever path is further along.")
        }.runCard()
    }
    private func rule(_ title: String, _ body: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            Text(body).font(.footnote).foregroundStyle(.secondary).lineSpacing(4)
        }
    }
}
