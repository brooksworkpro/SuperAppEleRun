import SwiftUI

/// Only explicit Use saves; selection and the preview palette remain private to this screen.
struct RunnerThemesView: View {
    @Environment(EleRunStore.self) private var store
    @Binding var selection: String
    private var theme: AppColorway { AppColorway.all.first { $0.id == selection } ?? AppColorway.all[0] }
    private var current: String {
        AppColorway.all.first { $0.id == store.preferences.appTheme && store.runnerVault.owns($0) }?.id ?? "Ember"
    }
    private var owned: Bool { store.runnerVault.owns(theme) }
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 4)

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            LazyVGrid(columns: columns, alignment: .center, spacing: 16) {
                ForEach(AppColorway.all) { item in swatch(item) }
            }
            action
            Text("Ember is the Signature look. Other colorways recolor the whole app. Tap any colorway to preview it.")
                .font(.footnote).foregroundStyle(RunStyle.secondaryText)
        }
    }
    private func swatch(_ item: AppColorway) -> some View {
        let isOwned = store.runnerVault.owns(item)
        let isWearing = current == item.id
        let step = RunnerUnlockPath.step(item.id)?.number
        let status = isWearing ? "Wearing" : isOwned ? "Ready" : "Step \(step ?? 0)"
        let spoken = isWearing ? "\(item.name), wearing." : isOwned
            ? "\(item.name), ready. Preview." : "\(item.name), locked, step \(step ?? 0). Preview."
        return Button { selection = item.id } label: {
            VStack(spacing: 8) {
                ThemeSwatch(theme: item, locked: !isOwned, selected: selection == item.id)
                Text(item.name).font(.system(size: 12, weight: .semibold)).foregroundStyle(RunStyle.primaryText)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                Text(status).font(.caption2).foregroundStyle(isWearing ? RunStyle.accentText : RunStyle.tertiaryText)
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).contentShape(Rectangle())
        }.buttonStyle(.feedbackPlain).accessibilityLabel(spoken)
            .accessibilityAddTraits(selection == item.id ? .isSelected : [])
    }
    @ViewBuilder private var action: some View {
        if owned && current != theme.id {
            let palette = previewPalette
            Button {
                var next = store.preferences
                next.appTheme = theme.id
                store.setPreferences(next)
            } label: {
                Text("Use \(theme.name)").font(.headline).foregroundStyle(palette.actionLabel)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(palette.accent, in: RoundedRectangle(cornerRadius: 16))
                    .contentShape(RoundedRectangle(cornerRadius: 16))
                    .shadow(color: palette.accent.opacity(0.3), radius: 16, y: 5)
            }.buttonStyle(.feedbackPlain)
        } else {
            Text(actionTitle).font(.subheadline.weight(.semibold)).multilineTextAlignment(.center)
                .foregroundStyle(RunStyle.secondaryText).padding(.horizontal, 12)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(RunStyle.elevated, in: RoundedRectangle(cornerRadius: 16))
        }
    }
    private var actionTitle: String {
        if current == theme.id { return "Wearing \(theme.name)" }
        guard let step = RunnerUnlockPath.step(theme.id) else { return "Ready" }
        return "Unlocks at step \(step.number) · \(step.activityDays) activity days"
    }
    private var previewPalette: BrandPalette {
        let palette = BrandPalette()
        palette.name = theme.id
        return palette
    }
}

private struct ThemeSwatch: View {
    let theme: AppColorway
    let locked: Bool
    let selected: Bool
    var body: some View {
        circle.frame(width: 56, height: 56).opacity(locked ? 0.55 : 1)
            .padding(4)
            .overlay(Circle().strokeBorder(selected ? RunStyle.primaryText : .clear, lineWidth: 2))
            .shadow(color: selected ? theme.color.opacity(0.35) : .clear, radius: 10)
            .overlay(alignment: .bottomTrailing) {
                if locked {
                    Image(systemName: "lock.fill").font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(RunStyle.secondaryText).frame(width: 19, height: 19)
                        .background(RunStyle.elevated, in: Circle())
                        .overlay(Circle().strokeBorder(.white.opacity(0.12), lineWidth: 1))
                }
            }
    }
    @ViewBuilder private var circle: some View {
        if theme.id == "Ember" {
            Circle().fill(LinearGradient(stops: [.init(color: theme.color, location: 0.5),
                                                 .init(color: Color(hex: 0x2BD9C6), location: 0.5)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
        } else {
            Circle().fill(RadialGradient(stops: [
                .init(color: Color(hex: Contrast.mix(theme.hex, toward: 0xFFFFFF, amount: 0.35)), location: 0),
                .init(color: theme.color, location: 0.6), .init(color: Color(hex: theme.deep), location: 1)],
                center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: 56))
        }
    }
}

/// Today's climb in the evening, in the previewed colorway.
struct RunnerThemePreview: View {
    @Environment(EleRunStore.self) private var store
    let theme: AppColorway
    private static let height: CGFloat = 308
    private var palette: BrandPalette {
        let palette = BrandPalette()
        palette.name = theme.id
        return palette
    }
    var body: some View {
        let palette = palette
        GeometryReader { geometry in
            let scale = geometry.size.width / ClimbTrail.shared.space[0]
            ClimbScene(time: .evening, age: store.cardioAge, palette: palette, lift: 154 * scale, pictureWidth: geometry.size.width)
        }
        .frame(height: Self.height)
        .overlay(alignment: .bottom) {
            Text("Start").font(.footnote.weight(.semibold)).foregroundStyle(palette.actionLabel)
                .frame(maxWidth: .infinity, minHeight: 40).background(palette.accent, in: Capsule())
                .shadow(color: palette.accent.opacity(0.35), radius: 12, y: 4).padding(Space.x16)
        }
        .clipShape(RoundedRectangle(cornerRadius: 28))
        .overlay(RoundedRectangle(cornerRadius: 28)
            .strokeBorder(palette.isSignature ? .white.opacity(0.1) : palette.accent.opacity(0.3), lineWidth: 1))
        .contentShape(.accessibility, Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Preview of Today in \(theme.name), \(palette.isSignature ? "the Signature look" : "a Colorway look").")
    }
}
