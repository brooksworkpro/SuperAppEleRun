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
        RunnerStage(preview: item, controls: false).frame(height: 320)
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
            Text(item.requirements.map(\.label).joined(separator: " + "))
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
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 12) {
                    Eyebrow(text: "A collection for the long run")
                    Text("Your progress,\nmade tangible.").font(.largeTitle.weight(.medium)).tracking(-1)
                    Text("70 pieces. Six tiers. No finish line to rush toward.").font(.subheadline).foregroundStyle(.secondary)
                }
                rules
                tierGuide
                Text("These are cosmetic milestones, not training prescriptions. Follow your plan, respect symptoms and rest when you need to. There's no speed bonus, no daily streak to protect and no deadline.")
                    .font(.subheadline).foregroundStyle(.secondary).lineSpacing(4)
            }.padding(24)
        }.background(RunStyle.canvas(scheme)).navigationTitle("How rewards work").navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
    }
    private var rules: some View {
        VStack(alignment: .leading, spacing: 20) {
            rule("Real journal activity", "Saved walks and runs of at least 10 minutes qualify. Workouts give one progression credit per local calendar day, even if you save more than one. Your workout history and XP still work exactly as before.")
            rule("Distance & special challenges", "Distance is the total entered on qualifying workouts, in kilometers. It isn't GPS-verified. Morning means 5–9 am; evening means 8 pm or later, using the saved start time. Weekend challenges use local dates.")
            rule("Consistency without daily pressure", "An active week or month needs one qualifying day. A weekly streak needs at least two separate qualifying days each week. Rewards use your best streak, so a break never takes away progress already achieved.")
            rule("Earn it once. Keep it.", "Unlocked pieces stay yours—even if you edit or delete a workout later. Current progress for locked pieces reflects the journal. Existing equipped cosmetics are carried over to the new collection.")
            rule("A long horizon", "Early pieces arrive over your first few workouts. The rarest editions require a year, two years or three years of activity. All conditions shown on a piece must be met. Preview any piece and track your own target.")
            rule("Sound & motion", "Use the speaker in Runner studio to mute reveal sounds. Sound follows your iPhone's silent setting. Pause the character at any time; Reduce Motion turns off running and reveal movement.")
        }.runCard()
    }
    private var tierGuide: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("The editions").font(.title2.weight(.medium))
            ForEach(RunnerTier.allCases) { tier in
                HStack(spacing: 16) {
                    Text(tier.numeral).font(.caption.weight(.medium)).tracking(2).frame(width: 32)
                    Text(tier.title).font(.subheadline)
                    Spacer()
                    Text("\(RunnerCatalog.all.filter { $0.tier == tier }.count) pieces").font(.caption).foregroundStyle(.secondary)
                }.foregroundStyle(tier.color).padding(.vertical, 5)
            }
        }
    }
    private func rule(_ title: String, _ body: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.subheadline.weight(.medium))
            Text(body).font(.caption).foregroundStyle(.secondary).lineSpacing(4)
        }
    }
}
