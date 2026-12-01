import SwiftUI

struct RunnerCustomizer: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var category = "Gear"
    @State private var locked: RunnerCollectible?
    private var columns: [GridItem] { Array(repeating: GridItem(.flexible(), spacing: 12), count: typeSize.isAccessibilitySize ? 2 : 3) }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                RunnerStage().aspectRatio(1.1, contentMode: .fit)
                levelCard
                Picker("Customize", selection: $category) {
                    ForEach(["Gear", "Colors", "Glow"], id: \.self) { Text($0).tag($0) }
                }.pickerStyle(.segmented)
                collection
                Text("Personalize your runner as you level up. 5 XP per active minute, no speed bonuses. Rest when you need to; your runner will be here.")
                    .font(.caption).foregroundStyle(.secondary)
            }.padding(20).padding(.bottom, 24)
        }.background(RunStyle.canvas(scheme)).navigationTitle("Your runner").navigationBarTitleDisplayMode(.inline)
            .alert("A little something to work toward", isPresented: Binding(get: { locked != nil }, set: { if !$0 { locked = nil } })) {
                Button("Got it", role: .cancel) { locked = nil }
            } message: { Text("\(locked?.name ?? "This collectible") unlocks at level \(locked?.level ?? 1). Keep building your habit at your own pace; no purchases are needed.") }
    }
    private var levelCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Level \(store.level) · \(store.levelName)").font(.title3.bold())
                Spacer(minLength: 4)
                Text("\(store.tierName) tier").font(.caption).foregroundStyle(.secondary)
            }
            SwiftUI.ProgressView(value: Double(store.totalXP % 500), total: 500).tint(RunStyle.orange)
            Text("\(store.totalXP % 500) / 500 XP to Level \(store.level + 1)").font(.caption).foregroundStyle(.secondary)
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
            Text("Changes the glow around your runner, not your iPhone's app icon or the whole app theme.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
    private func group(_ title: String, items: [RunnerCollectible], selection: String, key: String) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).font(.title2.bold())
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(items) { item in itemButton(item, selected: selection == item.name, key: key) }
            }
        }
    }
    private func itemButton(_ item: RunnerCollectible, selected: Bool, key: String) -> some View {
        let unlocked = store.level >= item.level
        return Button { choose(item, key: key) } label: {
            VStack(spacing: 10) {
                ZStack {
                    Circle().fill(RunnerCollectible.color(item.name).opacity(unlocked ? 0.9 : 0.25)).frame(width: 42, height: 42)
                    Image(systemName: unlocked ? item.symbol : "lock.fill").font(.headline).foregroundStyle(.white)
                }
                Text(item.name).font(.caption.weight(.semibold)).multilineTextAlignment(.center).lineLimit(2)
                Text(selected ? "Wearing" : unlocked ? "Ready" : "Level \(item.level)")
                    .font(.caption2).foregroundStyle(selected ? RunStyle.orange : .secondary)
            }.frame(maxWidth: .infinity, minHeight: 112).padding(8)
                .background(RunStyle.card(scheme), in: RoundedRectangle(cornerRadius: 21))
                .overlay(RoundedRectangle(cornerRadius: 21).strokeBorder(selected ? RunStyle.orange : Color.primary.opacity(0.1), lineWidth: selected ? 2 : 1))
                .overlay(alignment: .topTrailing) {
                    if selected { Image(systemName: "checkmark.circle.fill").font(.caption).foregroundStyle(RunStyle.orange).padding(8) }
                }
        }.buttonStyle(.plain).accessibilityLabel("\(item.name), \(selected ? "selected" : unlocked ? "ready" : "unlocks at level \(item.level)")")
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
