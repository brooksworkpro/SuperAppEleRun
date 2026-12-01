import SwiftUI

struct RunnerCustomizer: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var slot: RunnerSlot? = nil
    @State private var ownedOnly = false
    @State private var selected: RunnerReward?
    @State private var reveal: RunnerRevealBatch?
    private var vault: RunnerVault { store.runnerVault }
    private var activity: RunnerActivity { store.runnerActivity }
    private var items: [RunnerReward] {
        RunnerCatalog.all.filter { (slot == nil || $0.slot == slot) && (!ownedOnly || vault.owns($0)) }
            .sorted { $0.tier.rawValue < $1.tier.rawValue }
    }
    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 12), count: typeSize.isAccessibilitySize ? 1 : 2)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                studioHeader
                RunnerStage().frame(height: 320)
                loadout
                if !vault.pending.isEmpty { revealButton }
                if let next = store.nextRunnerReward { RunnerNextReward(item: next) { selected = next } }
                collectionHeader
                categoryPicker
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(items) { item in
                        RunnerRewardCard(item: item, vault: vault, activity: activity) { selected = item }
                    }
                }
                collectionNote
            }.padding(.horizontal, 22).padding(.top, 18).padding(.bottom, 32)
        }
        .background(RunStyle.canvas(scheme)).navigationTitle("Runner studio").navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { NavigationLink { RunnerProgressInfo() } label: { Image(systemName: "info.circle") }.accessibilityLabel("How runner rewards work") } }
        .sheet(item: $selected) { RunnerRewardDetail(item: $0) }
        .fullScreenCover(item: $reveal) { RunnerUnlockReveal(batch: $0) }
    }

    private var studioHeader: some View {
        VStack(alignment: .leading, spacing: 8) {
            Eyebrow(text: "\(vault.tier.numeral) · \(vault.tier.title) collection")
            HStack(alignment: .firstTextBaseline) {
                Text("Built by you.").font(.largeTitle.weight(.medium)).tracking(-1.2)
                Spacer()
                soundButton
            }
            Text(store.state.isDemo ? "Sample journey · try on your collection" : "Your effort. Your signature.")
                .font(.subheadline).foregroundStyle(.secondary)
        }
    }

    private var soundButton: some View {
        Button {
            var next = vault
            next.soundEnabled.toggle()
            _ = store.saveRunnerVault(next)
        } label: {
            Image(systemName: vault.soundEnabled ? "speaker.wave.2" : "speaker.slash")
                .font(.subheadline).frame(width: 44, height: 44)
        }.buttonStyle(.plain).foregroundStyle(.secondary)
            .accessibilityLabel(vault.soundEnabled ? "Turn reward sound off" : "Turn reward sound on")
    }

    private var loadout: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 18) {
                ForEach(RunnerSlot.allCases) { category in
                    Button { selected = vault.selection(category) } label: {
                        VStack(spacing: 7) {
                            Image(systemName: category.symbol).font(.system(size: 19, weight: .light))
                                .foregroundStyle(vault.selection(category).color)
                                .frame(width: 48, height: 44)
                                .background(.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 12))
                            Text(category.title).font(.caption2).foregroundStyle(.secondary)
                        }
                    }.buttonStyle(.plain).accessibilityLabel("\(category.title): \(vault.selection(category).name). View equipped item.")
                }
            }
        }
    }

    private var revealButton: some View {
        Button { reveal = RunnerRevealBatch(items: vault.pending) } label: {
            HStack(spacing: 12) {
                Image(systemName: "shippingbox").font(.title3.weight(.light))
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(vault.pending.count) new \(vault.pending.count == 1 ? "unlock" : "unlocks")").font(.subheadline.weight(.medium))
                    Text("Earned from your saved activity. Reveal your gear.").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "arrow.up.right").font(.caption)
            }.padding(20).background(RunStyle.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: 20))
                .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(RunStyle.orange.opacity(0.3), lineWidth: 0.7))
        }.buttonStyle(.plain).foregroundStyle(.primary)
    }

    private var collectionHeader: some View {
        HStack {
            VStack(alignment: .leading, spacing: 6) {
                Text("The collection").font(.title2.weight(.medium)).tracking(-0.6)
                Text("\(vault.ownedCount) of \(RunnerCatalog.all.count) pieces · seven categories")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button { ownedOnly.toggle() } label: {
                Text(ownedOnly ? "Owned" : "All pieces").font(.caption.weight(.medium))
                    .padding(.horizontal, 14).frame(minHeight: 44)
                    .background(.primary.opacity(0.05), in: Capsule())
            }.buttonStyle(.plain).accessibilityLabel(ownedOnly ? "Showing owned items. Show all pieces" : "Showing all pieces. Show owned items")
        }
    }

    private var categoryPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                categoryButton(nil)
                ForEach(RunnerSlot.allCases) { category in categoryButton(category) }
            }
        }
    }
    private func categoryButton(_ category: RunnerSlot?) -> some View {
        Button { slot = category } label: {
            Text(category?.title ?? "All").font(.caption.weight(.medium))
                .padding(.horizontal, 17).frame(minHeight: 44)
                .foregroundStyle(slot == category ? RunStyle.canvas(scheme) : Color.primary.opacity(0.7))
                .background(slot == category ? Color.primary : Color.primary.opacity(0.04), in: Capsule())
        }.buttonStyle(.plain).accessibilityAddTraits(slot == category ? .isSelected : [])
    }
    private var collectionNote: some View {
        Text("Every piece is earned, not bought. Preview anything; equip what you've unlocked. Rest days never take away your collection.")
            .font(.caption).foregroundStyle(.secondary).lineSpacing(4)
    }
}

struct RunnerNextReward: View {
    @Environment(EleRunStore.self) private var store
    let item: RunnerReward
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 18) {
                RunnerItemArt(item: item).frame(width: 76, height: 76)
                VStack(alignment: .leading, spacing: 9) {
                    Eyebrow(text: store.runnerVault.trackedID == item.id ? "Your target" : "Within reach")
                    Text(item.name).font(.headline.weight(.medium)).foregroundStyle(.primary)
                    SwiftUI.ProgressView(value: store.runnerActivity.progress(item)).tint(RunStyle.orange)
                    Text(item.requirements.map(\.label).joined(separator: " + "))
                        .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                }
                Image(systemName: "arrow.up.right").font(.caption).foregroundStyle(.secondary)
            }.runCard()
        }.buttonStyle(.plain)
    }
}

struct RunnerRewardDetail: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    let item: RunnerReward
    private var owned: Bool { store.runnerVault.owns(item) }
    private var equipped: Bool { store.runnerVault.selection(item.slot).id == item.id }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    HStack { Eyebrow(text: "\(item.tier.numeral) · \(item.tier.title) / \(item.slot.title)"); Spacer() }
                    RunnerStage(preview: item).frame(height: 320)
                    VStack(alignment: .leading, spacing: 12) {
                        Text(item.name).font(.largeTitle.weight(.medium)).tracking(-1)
                        Text(owned ? (equipped ? "Equipped · your current look" : "Owned · ready to equip") : "Preview only · not yet unlocked")
                            .font(.caption.weight(.medium)).foregroundStyle(item.tier.color)
                        Text(item.description).font(.subheadline).foregroundStyle(.secondary).lineSpacing(4)
                    }
                    if !item.starter {
                        RunnerProgressRows(item: item, activity: store.runnerActivity)
                        if owned { Text("Permanently in your collection. Your milestones won't be lost if you edit your journal or take time off.").font(.caption).foregroundStyle(.secondary) }
                    }
                    action
                }.padding(24).padding(.bottom, 20)
            }.background(RunStyle.canvas(scheme)).navigationTitle("Piece preview").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
        }
    }
    private var action: some View {
        PrimaryButton(title: owned ? (equipped ? "Keep equipped" : "Equip piece") : "Track this unlock") {
            if owned {
                if store.equipRunnerReward(item) { dismiss() }
            } else {
                var vault = store.runnerVault
                vault.trackedID = item.id
                if store.saveRunnerVault(vault) { dismiss() }
            }
        }
    }
}
