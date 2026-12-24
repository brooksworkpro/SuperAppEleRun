import SwiftUI

struct RunnerCustomizer: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var section = Section.gear
    @State private var gearCategory = RunnerSlot.shoes
    @State private var selected: RunnerReward?
    @State private var reveal: RunnerRevealBatch?
    @State private var appearancePreview: RunnerAppearancePreview?
    @State private var colorTarget = RunnerSlot.finish
    @State private var customColor = false
    @State private var chooseBody = false
    @State private var previewTheme = "Ember"
    @State private var initializedTheme = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var theme: AppColorway { AppColorway.all.first { $0.id == previewTheme } ?? AppColorway.all[0] }
    private var vault: RunnerVault { store.runnerVault }
    private enum Section: String, CaseIterable, Identifiable {
        case gear = "Gear", colors = "Colors", poses = "Poses", themes = "Themes"
        var id: String { rawValue }
    }
    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 10), count: typeSize.isAccessibilitySize ? 2 : 3)
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                if section == .themes {
                    RunnerThemePreview(theme: theme)
                        .animation(reduceMotion ? nil : .easeInOut(duration: 0.5), value: previewTheme)
                } else { runnerHeader }
                sectionSwitcher
                collection
                collectionFooter
            }.padding(.horizontal, 20).padding(.bottom, 30)
        }.emberScreen().navigationTitle("Your runner").navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
            .toolbar { ToolbarItem(placement: .topBarTrailing) {
                NavigationLink { RunnerProgressInfo() } label: { Image(systemName: "info.circle").minimumTapTarget() }
                    .accessibilityLabel("How runner rewards work")
            } }
            .navigationPage(item: $selected) { RunnerRewardDetail(item: $0) }
            .fullScreenCover(item: $reveal) { RunnerUnlockReveal(batch: $0) }
            .sheet(item: $appearancePreview) { RunnerAppearancePreviewView(preview: $0) }
            .sheet(isPresented: $customColor) { RunnerCustomColorView(target: colorTarget) }
            .navigationDestination(isPresented: $chooseBody) { RunnerBodyChooser() }
            .onAppear {
                if !initializedTheme {
                    previewTheme = AppColorway.all.first { $0.id == store.preferences.appTheme && vault.owns($0) }?.id ?? "Ember"
                    initializedTheme = true
                }
                if !store.state.isDemo, vault.body == nil { chooseBody = true }
            }
    }
    private var runnerHeader: some View {
        VStack(spacing: 16) {
            RunnerStage(interactive: true).frame(height: 260).frame(maxWidth: .infinity).background(RunnerStageGlow())
            RunnerBodySwitch()
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { levelChip; tierChip }
                VStack(spacing: 8) { levelChip; tierChip }
            }.frame(maxWidth: .infinity)
        }
    }
    private var levelChip: some View {
        Text("Level \(store.level) · \(store.levelName)").font(.caption.weight(.semibold)).foregroundStyle(RunStyle.accentText)
            .padding(.horizontal, 12).frame(minHeight: 28).background(RunStyle.orange.opacity(0.14), in: Capsule())
    }
    private var tierChip: some View {
        Text("\(store.tierName) tier").font(.caption.weight(.semibold)).foregroundStyle(RunStyle.secondaryText)
            .padding(.horizontal, 12).frame(minHeight: 28).background(RunStyle.elevated, in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(0.1), lineWidth: 1))
    }
    private var sectionSwitcher: some View {
        HStack(spacing: 0) {
            ForEach(Section.allCases) { value in
                Button { section = value } label: {
                    Text(value.rawValue).font(.footnote.weight(.semibold)).frame(maxWidth: .infinity).frame(minHeight: 34)
                        .foregroundStyle(section == value ? Color(hex: 0x0B0B0C) : RunStyle.secondaryText)
                        .background(section == value ? RunStyle.primaryText : .clear, in: Capsule())
                }.buttonStyle(.feedbackPlain).accessibilityLabel("\(value.rawValue), tab")
                    .accessibilityAddTraits(section == value ? .isSelected : [])
            }
        }.dynamicTypeSize(...DynamicTypeSize.xxxLarge) // Four tabs share one row.
            .padding(4).background(RunStyle.elevated, in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(0.08), lineWidth: 1))
            .accessibilityElement(children: .contain).accessibilityLabel("Runner sections")
    }
    @ViewBuilder private var collection: some View {
        switch section {
        case .gear: gear
        case .colors: colorCollection
        case .poses: poses
        case .themes: themes
        }
    }
    private var gear: some View {
        VStack(spacing: 16) {
            RunnerCategoryChips(values: [.shoes, .headwear, .eyewear, .effect], selection: $gearCategory) { $0 == .effect ? "Trails" : $0.title }
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(RunnerCatalog.all.filter { $0.slot == gearCategory }) { item in
                    RunnerRewardCard(item: item, vault: vault, activity: store.runnerActivity) {
                        if vault.owns(item) { _ = store.equipRunnerReward(item) } else { selected = item }
                    }
                }
            }
        }
    }
    private var colorCollection: some View {
        VStack(alignment: .leading, spacing: 16) {
            RunnerCategoryChips(values: RunnerSlot.colorTargets, selection: $colorTarget) { $0 == .shoes ? "Footwear" : $0.colorTitle }
            Text("Colors unlock in order.").font(.caption).foregroundStyle(RunStyle.secondaryText)
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(RunnerSolidColor.all) { color in
                    RunnerCollectionTile(title: color.name, owned: color.id == "finish-stone" || vault.hasUnlocked(color.id), selected: colorSelected(color), caption: RunnerUnlockPath.shortCaption(color.id), action: { selectColor(color) }) {
                        Circle().fill(color.color).frame(width: 40, height: 40)
                    }
                }
                ColorWheelTile(owned: vault.ownsColorWheel) { customColor = true }
            }
            Text("New gear starts with its original color. Previewing does not unlock it.").font(.caption).foregroundStyle(RunStyle.secondaryText)
        }
    }
    private func colorSelected(_ color: RunnerSolidColor) -> Bool {
        if colorTarget == .finish { return vault.selection(.finish).id == color.id && vault.gearColors?[colorTarget.rawValue] == nil }
        return vault.colorHex(colorTarget) == color.hex
    }
    private func selectColor(_ color: RunnerSolidColor) {
        guard color.id == "finish-stone" || vault.hasUnlocked(color.id) else { selected = RunnerCatalog.item(color.id); return }
        if colorTarget == .finish, let item = RunnerCatalog.item(color.id) { _ = store.equipRunnerReward(item) }
        else {
            var next = vault
            if next.gearColors == nil { next.gearColors = [:] }
            next.gearColors?[colorTarget.rawValue] = color.hex
            _ = store.saveRunnerVault(next)
        }
    }
    private var poses: some View {
        LazyVGrid(columns: columns, spacing: 10) {
            ForEach(RunnerPose.all) { pose in
                RunnerCollectionTile(title: pose.name, owned: vault.owns(pose), selected: vault.currentPose == pose.id, caption: RunnerUnlockPath.shortCaption(pose.id), action: {
                    if vault.owns(pose) { var next = vault; next.poseID = pose.id; _ = store.saveRunnerVault(next) }
                    else { appearancePreview = .pose(pose) }
                }) {
                    RunnerStage(pose: pose.id, animated: false, interactive: false).frame(width: 40, height: 44).allowsHitTesting(false)
                }
            }
        }
    }
    private var themes: some View { RunnerThemesView(selection: $previewTheme) }
    private var collectionFooter: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !vault.pending.isEmpty { revealButton }
            if !RunnerCatalog.savedPieces(in: vault).isEmpty {
                NavigationLink("Earlier collection") { EarlierRunnerCollection() }.font(.footnote).foregroundStyle(RunStyle.secondaryText).frame(minHeight: 44)
            }
            Text("One new piece every 3 activity days. Previewing doesn't unlock anything.").font(.footnote).foregroundStyle(RunStyle.secondaryText)
            if store.state.isDemo { Text("Sample mode. Try earned pieces.").font(.footnote).foregroundStyle(RunStyle.secondaryText) }
        }
    }
    private var revealButton: some View {
        Button { reveal = RunnerRevealBatch(items: vault.pending) } label: {
            HStack {
                if !typeSize.isAccessibilitySize { Image(systemName: "checkmark.seal") }
                Text("\(vault.pending.count) new \(vault.pending.count == 1 ? "piece" : "pieces") earned")
                Spacer()
                if !typeSize.isAccessibilitySize { Text("View").font(.caption) }
                Image(systemName: "chevron.right").font(.caption2)
            }.font(RunType.subheadline)
        }.buttonStyle(SecondaryButtonStyle())
    }
}

private struct EarlierRunnerCollection: View {
    @Environment(EleRunStore.self) private var store
    @State private var selected: RunnerReward?
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Already yours").font(.title2.bold())
                Text("Earlier rewards stay unlocked. Wear them anytime.").font(.subheadline).foregroundStyle(.secondary)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 108))], spacing: 10) {
                    ForEach(RunnerCatalog.savedPieces(in: store.runnerVault)) { item in
                        RunnerRewardCard(item: item, vault: store.runnerVault, activity: store.runnerActivity) { selected = item }
                    }
                }
            }.padding(20)
        }.emberScreen().navigationTitle("Earlier collection").navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar).navigationPage(item: $selected) { RunnerRewardDetail(item: $0) }
    }
}
