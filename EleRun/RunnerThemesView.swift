import SwiftUI

/// The preview owns its palette; trying a swatch never changes the app's shared palette.
struct RunnerThemesView: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var selection = "Ember"
    @State private var initialized = false
    private var theme: AppColorway { AppColorway.all.first { $0.id == selection } ?? AppColorway.all[0] }
    private var wearing: Bool { store.preferences.appTheme == selection }
    private var owned: Bool { store.runnerVault.owns(theme) }
    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 10), count: typeSize.isAccessibilitySize ? 2 : 3)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            ZStack { RunnerThemePreview(theme: theme).id(theme.id).transition(.opacity) }
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.5), value: selection)
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(AppColorway.all) { item in swatch(item) }
            }
            action
        }.onAppear {
            guard !initialized else { return }
            selection = AppColorway.all.first { $0.id == store.preferences.appTheme && store.runnerVault.owns($0) }?.id ?? "Ember"
            initialized = true
        }
    }
    private func swatch(_ item: AppColorway) -> some View {
        AppearanceOptionTile(title: item.name, symbol: nil, color: item.color,
            owned: store.runnerVault.owns(item), selected: selection == item.id,
            caption: RunnerUnlockPath.shortCaption(item.id), selectedText: "Previewing") { selection = item.id }
            .accessibilityLabel("\(item.name), \(store.runnerVault.owns(item) ? "unlocked" : "locked"), \(selection == item.id ? "previewing" : "tap to preview")")
    }
    @ViewBuilder private var action: some View {
        if !owned {
            Label(RunnerUnlockPath.caption(theme.id), systemImage: "lock.fill")
                .font(.subheadline).foregroundStyle(RunStyle.secondaryText)
            Text("Preview only. Earlier pieces unlock first.").font(.caption).foregroundStyle(RunStyle.secondaryText)
        } else if wearing {
            Label("Wearing \(theme.name)", systemImage: "checkmark.circle.fill")
                .font(.headline).foregroundStyle(RunStyle.accentText).frame(maxWidth: .infinity, minHeight: 52)
        } else {
            Button("Use \(theme.name)") {
                var next = store.preferences
                next.appTheme = theme.id
                store.setPreferences(next)
            }.buttonStyle(PrimaryButtonStyle())
        }
    }
}

private struct RunnerThemePreview: View {
    let theme: AppColorway
    @State private var palette = BrandPalette()
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Live preview").font(.caption.weight(.semibold)).foregroundStyle(palette.secondaryText)
                Spacer()
                Text(theme.name).font(.caption.weight(.semibold)).foregroundStyle(palette.readableAccent)
            }
            Text("Good morning").font(.title2.bold())
            previewGauge
            HStack(spacing: 3) {
                Capsule().fill(palette.warmUp).frame(width: 30)
                ForEach(0..<6, id: \.self) { _ in
                    Capsule().fill(palette.accent)
                    Capsule().fill(palette.walk)
                }
                Capsule().fill(palette.warmUp).frame(width: 30)
            }.frame(height: 12)
            HStack {
                Text("Walk & jog").font(.headline)
                Spacer()
                Label("Start", systemImage: "play.fill").font(.footnote.weight(.semibold))
                    .foregroundStyle(palette.actionLabel).padding(.horizontal, 16).padding(.vertical, 10)
                    .background(palette.accent, in: Capsule())
            }
        }.padding(20).foregroundStyle(RunStyle.primaryText)
            .background(RunStyle.surface, in: RoundedRectangle(cornerRadius: 22))
            .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(palette.accent.opacity(0.25)))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(theme.name) interface preview. Sample cardio age gauge, workout intervals and Start button. Preview only.")
            .onAppear { palette.name = theme.name }
    }
    private var previewGauge: some View {
        ZStack {
            Circle().trim(from: 0.16, to: 0.84).stroke(palette.neutral(0x2C2C30), style: StrokeStyle(lineWidth: 10, lineCap: .round))
            Circle().trim(from: 0.16, to: 0.65)
                .stroke(LinearGradient(colors: [palette.goal, palette.accent], startPoint: .leading, endPoint: .trailing), style: StrokeStyle(lineWidth: 10, lineCap: .round))
            VStack(spacing: 3) {
                Text("Cardio age").font(.caption).foregroundStyle(palette.secondaryText)
                Text("42").font(.system(size: 48, weight: .light, design: .rounded)).monospacedDigit()
                Text("Sample").font(.caption2).foregroundStyle(palette.secondaryText)
            }
        }.rotationEffect(.degrees(0)).frame(height: 160).frame(maxWidth: .infinity)
    }
}
