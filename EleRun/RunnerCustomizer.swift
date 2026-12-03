import SwiftUI

struct RunnerCustomizer: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var section = Section.gear
    @State private var selected: RunnerReward?
    @State private var reveal: RunnerRevealBatch?
    @State private var appearancePreview: RunnerAppearancePreview?
    @State private var colorTarget = RunnerSlot.finish
    @State private var customColor = false
    private var vault: RunnerVault { store.runnerVault }

    private enum Section: String, CaseIterable, Identifiable {
        case gear = "Gear", colors = "Colors", poses = "Poses", themes = "Themes"
        var id: String { rawValue }
    }
    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 12), count: typeSize.isAccessibilitySize ? 2 : 3)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                RunnerStage().frame(height: 270).frame(maxWidth: .infinity)
                progressCard
                Picker("Runner section", selection: $section.selectionFeedback()) {
                    ForEach(Section.allCases) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented)
                collection
                collectionNote
                if !vault.pending.isEmpty { revealButton }
                if !RunnerCatalog.savedPieces(in: vault).isEmpty {
                    NavigationLink("Earlier collection") { EarlierRunnerCollection() }
                        .font(.footnote).foregroundStyle(.secondary).frame(minHeight: 44)
                }
            }.padding(.horizontal, 20).padding(.bottom, 30)
        }
        .background(RunStyle.canvas(scheme)).navigationTitle("Your runner").navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar { ToolbarItem(placement: .topBarTrailing) {
            NavigationLink { RunnerProgressInfo() } label: { Image(systemName: "info.circle") }
                .accessibilityLabel("How runner rewards work")
        } }
        .sheet(item: $selected) { RunnerRewardDetail(item: $0) }
        .fullScreenCover(item: $reveal) { RunnerUnlockReveal(batch: $0) }
        .sheet(item: $appearancePreview) { RunnerAppearancePreviewView(preview: $0) }
        .sheet(isPresented: $customColor) { RunnerCustomColorView(target: colorTarget) }
    }

    private var progressCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Level \(store.level) · \(store.levelName)").font(.headline)
                    Spacer()
                    Text("\(store.tierName) tier").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                }
                Text("Level \(store.level) · \(store.levelName)").font(.headline)
            }
            if let next = store.nextRunnerUnlock {
                Text("Next: \(next.name) · \(min(store.runnerActivity[.workouts], next.activityDays))/\(next.activityDays) activity days")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(RunStyle.orange)
            }
            Text("One new option every three activity days. No skipped steps. Color wheel last.").font(.caption).foregroundStyle(.secondary)
            SwiftUI.ProgressView(value: store.levelJourney.fraction).tint(RunStyle.orange)
            Text(store.levelJourney.caption).font(.caption).monospacedDigit().foregroundStyle(.secondary)
        }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(RunStyle.card(scheme), in: RoundedRectangle(cornerRadius: 22))
            .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(RunStyle.hairline(scheme), lineWidth: 0.5))
    }

    @ViewBuilder private var collection: some View {
        switch section {
        case .gear:
            slotGrid(.headwear, title: "Headwear")
            slotGrid(.eyewear, title: "Eyewear")
            slotGrid(.shoes, title: "Shoes")
            slotGrid(.effect, title: "Trails")
        case .colors: colorCollection
        case .poses: poses
        case .themes: themes
        }
    }

    private func slotGrid(_ slot: RunnerSlot, title: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.title2.bold())
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(RunnerCatalog.all.filter { $0.slot == slot }) { item in
                    RunnerRewardCard(item: item, vault: vault, activity: store.runnerActivity) {
                        if vault.owns(item) { _ = store.equipRunnerReward(item) }
                        else { selected = item }
                    }
                }
            }
        }
    }

    private var colorCollection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Solid colors").font(.title2.bold())
            Picker("Apply color to", selection: $colorTarget.selectionFeedback()) {
                ForEach(RunnerSlot.colorTargets) { Text($0.colorTitle).tag($0) }
            }
            Text("Colors unlock for every part of your runner, in the same ordered path as gear, trails, poses and themes. The custom wheel is the final reward.")
                .font(.caption).foregroundStyle(.secondary)
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(RunnerSolidColor.all) { color in
                    if colorTarget == .finish, let item = RunnerCatalog.item(color.id) {
                        RunnerRewardCard(item: item, vault: vault, activity: store.runnerActivity) {
                            if vault.owns(item) { _ = store.equipRunnerReward(item) }
                            else { selected = item }
                        }
                    } else {
                        AppearanceOptionTile(title: color.name, symbol: nil, color: color.color,
                            owned: color.id == "finish-stone" || vault.hasUnlocked(color.id),
                            selected: vault.colorHex(colorTarget) == color.hex,
                            caption: RunnerUnlockPath.caption(color.id)) {
                            if color.id == "finish-stone" || vault.hasUnlocked(color.id) {
                                var next = vault
                                if next.gearColors == nil { next.gearColors = [:] }
                                next.gearColors?[colorTarget.rawValue] = color.hex
                                _ = store.saveRunnerVault(next)
                            } else { selected = RunnerCatalog.item(color.id) }
                        }
                    }
                }
                ColorWheelTile(owned: vault.ownsColorWheel) { customColor = true }
            }
            Text("Selecting a new gear style restores its original color. The ordered path earns your colors; opening a preview never unlocks them.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private var poses: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Poses").font(.title2.bold())
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(RunnerPose.all) { pose in
                    AppearanceOptionTile(title: pose.name, symbol: pose.symbol, color: RunStyle.orange,
                                         owned: vault.owns(pose), selected: vault.currentPose == pose.id, caption: pose.label(units: store.preferences.units)) {
                        if vault.owns(pose) {
                            var next = vault; next.poseID = pose.id
                            _ = store.saveRunnerVault(next)
                        } else { appearancePreview = .pose(pose) }
                    }
                }
            }
        }
    }

    private var themes: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("App theme").font(.title2.bold())
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(AppColorway.all) { theme in
                    AppearanceOptionTile(title: theme.name, symbol: nil, color: theme.color,
                                         owned: vault.owns(theme), selected: store.preferences.appTheme == theme.name,
                                         caption: RunnerUnlockPath.caption(theme.id), selectedText: "In use") {
                        if vault.owns(theme) {
                            var next = store.preferences; next.appTheme = theme.name
                            store.setPreferences(next)
                        } else { appearancePreview = .theme(theme) }
                    }
                }
            }
        }
    }

    private var collectionNote: some View {
        Text(store.state.isDemo ? "Sample journey · preview every piece and try on earned styles. Distances are rounded for display; unlocks use the recorded distance." : "Preview locked pieces and wear what you’ve earned. Rest days never take away your collection. Distances are rounded for display; unlocks use the recorded distance.")
            .font(.footnote).foregroundStyle(.secondary).lineSpacing(3)
    }

    private var revealButton: some View {
        Button { reveal = RunnerRevealBatch(items: vault.pending) } label: {
            HStack {
                Image(systemName: "checkmark.seal")
                Text("\(vault.pending.count) new \(vault.pending.count == 1 ? "piece" : "pieces") earned")
                Spacer()
                Text("View").font(.caption)
                Image(systemName: "chevron.right").font(.caption2)
            }.font(.subheadline).padding(16)
                .background(RunStyle.card(scheme), in: RoundedRectangle(cornerRadius: 18))
        }.buttonStyle(.feedbackPlain).foregroundStyle(RunStyle.orange)
    }
}

private struct EarlierRunnerCollection: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @State private var selected: RunnerReward?
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Already yours").font(.title2.bold())
                Text("Your earlier rewards stay unlocked. Choose any piece here to wear it again.")
                    .font(.subheadline).foregroundStyle(.secondary)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 108))], spacing: 12) {
                    ForEach(RunnerCatalog.savedPieces(in: store.runnerVault)) { item in
                        RunnerRewardCard(item: item, vault: store.runnerVault, activity: store.runnerActivity) { selected = item }
                    }
                }
            }.padding(20)
        }.background(RunStyle.canvas(scheme)).navigationTitle("Earlier collection").navigationBarTitleDisplayMode(.inline)
            .sheet(item: $selected) { RunnerRewardDetail(item: $0) }
    }
}
