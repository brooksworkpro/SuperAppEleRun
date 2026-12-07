import SwiftUI

extension EleRunStore {
    /// Claim before presentation, so dismissing or restoring a backup never repeats a shown moment.
    func claimNewColorway() -> AppColorway? {
        guard !state.isDemo, state.activeSession == nil else { return nil }
        var vault = runnerVault
        let owned = AppColorway.all.filter { vault.owns($0) }
        guard let newest = owned.last(where: { !(vault.celebratedThemes ?? []).contains($0.id) }) else { return nil }
        vault.celebratedThemes = Array(Set((vault.celebratedThemes ?? []) + owned.map(\.id))).sorted()
        guard saveRunnerVault(vault) else { return nil }
        return newest
    }
}

struct ColorwayMoment: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let theme: AppColorway
    @State private var appeared = false
    @State private var played = false
    private var readable: Color { Color(hex: Contrast.onDark(theme.hex)) }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    artwork
                    Text("A new colorway").font(.footnote.weight(.semibold)).foregroundStyle(readable)
                    Text(theme.name).font(RunType.largeTitle)
                    Text("A new look for the same journey.").font(.subheadline).foregroundStyle(RunStyle.secondaryText)
                    Text("Your activity days unlocked \(theme.name).").font(.subheadline).foregroundStyle(RunStyle.secondaryText)
                    Button("Use \(theme.name)") { useTheme() }.buttonStyle(PrimaryButtonStyle())
                    Button("Keep my current look") { dismiss() }
                        .font(.subheadline).foregroundStyle(RunStyle.secondaryText).frame(minHeight: 44)
                }.multilineTextAlignment(.center).padding(20)
            }.emberScreen().navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .topBarLeading) { AppBackButton() } }
                .task {
                    guard !played else { return }
                    played = true
                    RewardFeedback.play(sound: store.runnerVault.soundEnabled)
                    withAnimation(reduceMotion ? nil : .spring(duration: 0.9, bounce: 0.15)) { appeared = true }
                }
        }
    }
    private var artwork: some View {
        ZStack {
            Circle().fill(RadialGradient(colors: [theme.color.opacity(0.32), .clear], center: .center, startRadius: 10, endRadius: 150))
            Circle().stroke(theme.color.opacity(0.2), lineWidth: 2).padding(22)
            RunnerStage(animated: !reduceMotion, accent: theme.color).frame(height: 250)
        }.frame(height: 300).scaleEffect(appeared || reduceMotion ? 1 : 0.94).accessibilityHidden(true)
    }
    private func useTheme() {
        guard store.runnerVault.owns(theme) else { return }
        var next = store.preferences
        next.appTheme = theme.id
        store.setPreferences(next)
        if store.preferences.appTheme == theme.id { dismiss() }
    }
}
