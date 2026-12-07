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
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    var previewReduceMotion = false
    private var reduceMotion: Bool { previewReduceMotion || systemReduceMotion }
    let theme: AppColorway
    @State private var palette: BrandPalette
    @State private var appeared = false
    @State private var played = false
    @AccessibilityFocusState private var titleFocused: Bool
    @ScaledMetric(relativeTo: .largeTitle) private var nameSize = 46.0
    @ScaledMetric(relativeTo: .footnote) private var eyebrowSize = 13.0
    @ScaledMetric(relativeTo: .subheadline) private var detailSize = 15.0

    init(theme: AppColorway, previewReduceMotion: Bool = false) {
        self.previewReduceMotion = previewReduceMotion
        self.theme = theme
        let palette = BrandPalette()
        palette.name = theme.id
        _palette = State(initialValue: palette)
    }

    private var step: RunnerUnlockStep? { RunnerUnlockPath.step(theme.id) }
    private var currentName: String {
        AppColorway.all.first { $0.id == store.preferences.appTheme && store.runnerVault.owns($0) }?.name ?? "Ember"
    }
    private var earnedLine: String {
        guard let step else { return "\(theme.name) recolors the whole app." }
        return "Earned at step \(step.number) · \(step.activityDays) activity days. \(theme.name) recolors the whole app."
    }
    private var announcement: String {
        guard let step else { return "New colorway, \(theme.name). \(theme.name) recolors the whole app." }
        return "New colorway, \(theme.name). Earned at step \(step.number), \(step.activityDays) activity days. \(theme.name) recolors the whole app."
    }

    var body: some View {
        ZStack(alignment: .top) {
            palette.neutral(0).overlay(alignment: .top) { wash }.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 24) {
                    heading
                    artwork
                    details
                }.frame(maxWidth: .infinity).padding(.horizontal, 24).padding(.vertical, 24)
            }.scrollBounceBehavior(.basedOnSize)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { actions }
        .task { await arrive() }
    }

    private var wash: some View {
        let stops: [Gradient.Stop] = [
            .init(color: palette.accent.opacity(0.44), location: 0),
            .init(color: palette.deep.opacity(0.14), location: 0.6),
            .init(color: palette.accent.opacity(0), location: 1)
        ]
        return Ellipse().fill(RadialGradient(stops: stops, center: .center, startRadius: 0, endRadius: 310))
            .frame(width: 570, height: 620).offset(y: -170)
            .scaleEffect(appeared || reduceMotion ? 1 : 0.7, anchor: .top)
            .opacity(appeared || reduceMotion ? 1 : 0)
            .animation(reduceMotion ? nil : .easeOut(duration: 1.2), value: appeared)
            .allowsHitTesting(false).accessibilityHidden(true)
    }

    private var heading: some View {
        VStack(spacing: 10) {
            Text("New colorway").font(.system(size: eyebrowSize, weight: .semibold))
                .foregroundStyle(palette.light)
            Text(theme.name).font(.system(size: nameSize, weight: .bold))
                .foregroundStyle(palette.neutral(0xF5F5F7, text: true))
                .shadow(color: palette.accent.opacity(0.45), radius: 24)
        }
        .multilineTextAlignment(.center)
        .accessibilityElement(children: .ignore).accessibilityLabel(announcement)
        .accessibilityAddTraits(.isHeader).accessibilityFocused($titleFocused)
    }

    private var artwork: some View {
        ZStack {
            if !reduceMotion { ColorwayMomentRings(color: palette.light) }
            RunnerStage(animated: !reduceMotion, accent: palette.accent).frame(height: 240)
        }.frame(height: 240).accessibilityHidden(true)
    }

    private var details: some View {
        VStack(spacing: 24) {
            HStack(alignment: .top, spacing: 0) {
                swatch("Jogs", color: palette.accent, glow: true)
                swatch("Goal", color: palette.goal)
                swatch("Walks", color: palette.walk)
                swatch("Warm-up", color: palette.warmUp)
            }
            Text(earnedLine).font(.system(size: detailSize))
                .foregroundStyle(palette.secondaryText).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true).accessibilityHidden(true)
        }
        .offset(y: appeared || reduceMotion ? 0 : 10)
        .opacity(appeared || reduceMotion ? 1 : 0)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.5).delay(0.7), value: appeared)
    }

    private func swatch(_ name: String, color: Color, glow: Bool = false) -> some View {
        VStack(spacing: 8) {
            Circle().fill(color).frame(width: 34, height: 34)
                .shadow(color: palette.accent.opacity(glow ? 0.5 : 0), radius: 12)
            Text(name).font(.footnote).foregroundStyle(palette.secondaryText)
        }.frame(maxWidth: .infinity).accessibilityElement(children: .ignore).accessibilityLabel(name)
    }

    private var actions: some View {
        VStack(spacing: 8) {
            Button(action: useTheme) {
                Text("Use \(theme.name)").font(.headline).foregroundStyle(palette.actionLabel)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(palette.accent, in: RoundedRectangle(cornerRadius: 16))
                    .contentShape(RoundedRectangle(cornerRadius: 16))
                    .shadow(color: palette.accent.opacity(0.35), radius: 18, y: 5)
            }.buttonStyle(.feedbackPlain)
            Button { dismiss() } label: {
                Text("Keep \(currentName)").font(.subheadline).foregroundStyle(palette.secondaryText)
                    .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
            }.buttonStyle(.feedbackPlain)
        }.padding(.horizontal, 24).padding(.top, 16).padding(.bottom, 12)
            .background(palette.neutral(0))
    }

    private func arrive() async {
        guard !played else { return }
        played = true
        RewardFeedback.play(sound: store.runnerVault.soundEnabled)
        appeared = true
        do { try await Task.sleep(for: .milliseconds(350)) } catch { return }
        titleFocused = true
    }

    private func useTheme() {
        guard store.runnerVault.owns(theme) else { return }
        var next = store.preferences
        next.appTheme = theme.id
        store.setPreferences(next)
        if store.preferences.appTheme == theme.id { dismiss() }
    }
}

private struct ColorwayMomentRings: View {
    let color: Color
    @State private var expanded = false
    @State private var visible = false

    var body: some View {
        ZStack {
            Circle().stroke(color, lineWidth: 1).frame(width: 172, height: 172)
            Circle().stroke(color, lineWidth: 1).frame(width: 208, height: 208)
        }
        .scaleEffect(expanded ? 1.8 : 0.6).opacity(visible && !expanded ? 0.32 : 0)
        .task {
            do { try await Task.sleep(for: .milliseconds(500)) } catch { return }
            visible = true
            do { try await Task.sleep(for: .milliseconds(16)) } catch { return }
            withAnimation(.easeOut(duration: 1.8).repeatCount(2, autoreverses: false)) { expanded = true }
        }
    }
}
