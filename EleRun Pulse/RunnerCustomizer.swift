import SwiftUI

struct RunnerCustomizer: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var category = "Gear"
    @State private var locked: RunnerCollectible?
    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 12), count: typeSize.isAccessibilitySize ? 2 : 3)
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 30) {
                RunnerStage().frame(height: 230).padding(.top, 12)
                levelCard
                Picker("Customize", selection: $category) {
                    ForEach(["Gear", "Colors", "Glow"], id: \.self) { Text($0).tag($0) }
                }.pickerStyle(.segmented)
                collection
                Text("Personalize your runner as you level up. 5 XP per active minute, no speed bonuses. Rest when you need to; your runner will be here.")
                    .font(.caption).foregroundStyle(.secondary).lineSpacing(3)
            }.padding(24).padding(.bottom, 20)
        }.background(RunStyle.canvas(scheme)).navigationTitle("Your runner").navigationBarTitleDisplayMode(.inline)
            .alert("Unlock requirement", isPresented: Binding(get: { locked != nil }, set: { if !$0 { locked = nil } })) {
                Button("Got it", role: .cancel) { locked = nil }
            } message: { Text("\(locked?.name ?? "This collectible") unlocks at level \(locked?.level ?? 1). Keep building your habit at your own pace; no purchases are needed.") }
    }

    private var levelCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("Level \(store.level)").font(.title2.weight(.medium)).tracking(-0.5)
                Spacer(minLength: 4)
                Text("\(store.tierName) tier").font(.caption).foregroundStyle(.secondary)
            }
            Text(store.levelName).font(.subheadline).foregroundStyle(.secondary)
            SwiftUI.ProgressView(value: Double(store.totalXP % 500), total: 500).tint(RunStyle.orange)
            Text("\(store.totalXP % 500) / 500 XP to Level \(store.level + 1)")
                .font(.caption).monospacedDigit().foregroundStyle(.secondary)
        }.runCard()
    }

    @ViewBuilder private var collection: some View {
        if category == "Gear" {
            group("Headwear", items: RunnerCollectible.headwear, selection: store.preferences.headwear, key: "headwear")
            group("Eyewear", items: RunnerCollectible.eyewear, selection: store.preferences.eyewear, key: "eyewear")
        } else if category == "Colors" {
            group("Runner color", items: RunnerCollectible.colors, selection: store.preferences.runnerColor, key: "color")
        } else {
            group("Runner glow", items: RunnerCollectible.glows, selection: store.preferences.appTheme, key: "glow")
            Text("A subtle accent beneath your runner. Your app theme and iPhone app icon stay unchanged.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func group(_ title: String, items: [RunnerCollectible], selection: String, key: String) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(title).font(.title3.weight(.medium)).tracking(-0.3)
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(items) { item in itemButton(item, selected: selection == item.name, key: key) }
            }
        }
    }

    private func itemButton(_ item: RunnerCollectible, selected: Bool, key: String) -> some View {
        let unlocked = store.level >= item.level
        return Button { choose(item, key: key) } label: {
            VStack(spacing: 12) {
                itemPreview(item, key: key, unlocked: unlocked)
                Text(item.name).font(.caption.weight(.medium)).multilineTextAlignment(.center).lineLimit(2)
                Text(selected ? "Selected" : unlocked ? "Available" : "Level \(item.level)")
                    .font(.caption2).foregroundStyle(.secondary)
            }.frame(maxWidth: .infinity, minHeight: 110).padding(10)
                .background(RunStyle.card(scheme), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(selected ? Color.primary.opacity(0.65) : Color.primary.opacity(0.08), lineWidth: 0.8))
                .overlay(alignment: .topTrailing) {
                    if selected {
                        Image(systemName: "checkmark").font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.primary).padding(10)
                    }
                }
        }.buttonStyle(.plain)
            .accessibilityLabel("\(item.name), \(selected ? "selected" : unlocked ? "ready" : "unlocks at level \(item.level)")")
    }

    @ViewBuilder private func itemPreview(_ item: RunnerCollectible, key: String, unlocked: Bool) -> some View {
        ZStack {
            if key == "color" || key == "glow" {
                Circle().fill(RunnerCollectible.color(item.name).gradient)
                    .saturation(0.65).opacity(unlocked ? 1 : 0.35)
                    .overlay(Circle().strokeBorder(.white.opacity(0.2), lineWidth: 0.7))
            } else {
                Image(systemName: item.symbol).font(.system(size: 25, weight: .light))
                    .foregroundStyle(unlocked ? Color.primary.opacity(0.75) : Color.secondary.opacity(0.45))
            }
            if !unlocked {
                Image(systemName: "lock.fill").font(.system(size: 11, weight: .medium))
                    .foregroundStyle(key == "color" || key == "glow" ? .white : Color.secondary)
            }
        }.frame(width: 32, height: 32)
    }

    private func choose(_ item: RunnerCollectible, key: String) {
        guard store.level >= item.level else { locked = item; return }
        var preferences = store.preferences
        switch key {
        case "headwear": preferences.headwear = item.name
        case "eyewear": preferences.eyewear = item.name
        case "color": preferences.runnerColor = item.name
        default: preferences.appTheme = item.name
        }
        store.setPreferences(preferences)
    }
}
