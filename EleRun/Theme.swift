import SwiftUI
import Observation

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double((hex >> 16) & 255) / 255,
                  green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255, opacity: 1)
    }
    static func adaptive(dark: UInt32, light: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            UIColor(Color(hex: traits.userInterfaceStyle == .dark ? dark : light))
        })
    }
}

@MainActor @Observable
final class BrandPalette {
    static let shared = BrandPalette()
    var name = "Ember"
    private var colorway: AppColorway { AppColorway.all.first { $0.name == name } ?? AppColorway.all[0] }
    var isSignature: Bool { colorway.name == "Ember" }
    var hex: UInt32 { colorway.hex }
    var accent: Color { Color(hex: hex) }
    var deep: Color { Color(hex: colorway.deep) }
    var light: Color { Color(hex: Contrast.mix(hex, toward: 0xFFFFFF, amount: 0.45)) }
    var actionLabel: Color {
        Contrast.ratio(hex, 0x0B0B0C) >= Contrast.ratio(hex, 0xFFFFFF)
            ? Color(hex: 0x0B0B0C) : .white
    }
    var readableAccent: Color {
        let background = Contrast.mix(0x1C1C1F, toward: hex, amount: 0.12)
        return Color(hex: isSignature ? 0xFF8A57 : Contrast.onDark(hex, background: background))
    }
    var walk: Color { Color(hex: isSignature ? 0x2BD9C6 : 0x6B7486) }
    var warmUp: Color { Color(hex: isSignature ? 0x5E5CE6 : Contrast.mix(0x121214, toward: hex, amount: 0.30)) }
    var warmUpText: Color { isSignature ? Color(hex: 0x9C9BFF) : secondaryText }
    var walkText: Color { isSignature ? walk : secondaryText }
    var goal: Color { isSignature ? walk : light }
    var secondaryText: Color { neutral(0xA1A1A6, text: true) }
    func neutral(_ base: UInt32, text: Bool = false) -> Color {
        let tinted = isSignature ? base : Contrast.mix(base, toward: hex, amount: 0.12)
        return Color(hex: text ? Contrast.onDark(tinted) : tinted)
    }
}

/// WCAG relative luminance; these conversions affect presentation only.
enum Contrast {
    static func luminance(_ hex: UInt32) -> Double {
        let components = [Double((hex >> 16) & 255), Double((hex >> 8) & 255), Double(hex & 255)]
            .map { value -> Double in
                let channel = value / 255
                return channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
            }
        return components[0] * 0.2126 + components[1] * 0.7152 + components[2] * 0.0722
    }
    static func ratio(_ first: UInt32, _ second: UInt32) -> Double {
        let a = luminance(first), b = luminance(second)
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }
    static func mix(_ base: UInt32, toward tint: UInt32, amount: Double) -> UInt32 {
        let fraction = min(1, max(0, amount))
        func channel(_ shift: UInt32) -> UInt32 {
            let start = Double((base >> shift) & 255), end = Double((tint >> shift) & 255)
            return UInt32((start + (end - start) * fraction).rounded())
        }
        return (channel(16) << 16) | (channel(8) << 8) | channel(0)
    }
    /// Small colored text must also remain readable on tinted raised surfaces.
    static func onDark(_ hex: UInt32, background: UInt32 = 0x121214) -> UInt32 {
        var result = hex
        while ratio(result, background) < 4.5 {
            result = mix(result, toward: 0xFFFFFF, amount: 0.02)
        }
        return result
    }
    static func onWhite(_ hex: UInt32) -> UInt32 {
        var result = hex
        while ratio(result, 0xFFFFFF) < 4.5 {
            let r = UInt32(Double((result >> 16) & 255) * 0.97)
            let g = UInt32(Double((result >> 8) & 255) * 0.97)
            let b = UInt32(Double(result & 255) * 0.97)
            result = (r << 16) | (g << 8) | b
        }
        return result
    }
}

enum RunStyle {
    @MainActor static var isSignature: Bool { BrandPalette.shared.isSignature }
    @MainActor static var orange: Color { BrandPalette.shared.accent }
    @MainActor static var jog: Color { orange }
    @MainActor static var accentText: Color { BrandPalette.shared.readableAccent }
    @MainActor static var actionLabel: Color { BrandPalette.shared.actionLabel }
    static let primaryText = Color(hex: 0xF5F5F7)
    @MainActor static var secondaryText: Color { BrandPalette.shared.secondaryText }
    @MainActor static var tertiaryText: Color { BrandPalette.shared.neutral(0x8E8E93, text: true) }
    static let surface = Color(hex: 0x121214)
    @MainActor static var border: Color { BrandPalette.shared.neutral(0xFFFFFF).opacity(0.08) }
    @MainActor static var elevated: Color { BrandPalette.shared.neutral(0x1C1C1F) }
    @MainActor static var walk: Color { BrandPalette.shared.walk }
    @MainActor static var walkText: Color { BrandPalette.shared.walkText }
    @MainActor static var warmUp: Color { BrandPalette.shared.warmUp }
    @MainActor static var warmUpText: Color { BrandPalette.shared.warmUpText }
    @MainActor static var graphite: Color { BrandPalette.shared.neutral(0x2C2C30) }
    @MainActor static var goal: Color { BrandPalette.shared.goal }
    @MainActor static var positiveText: Color { goal }
    @MainActor static var measuredNumber: Color { isSignature ? goal : orange }
    @MainActor static var gapColors: [Color] {
        isSignature ? [goal, .white.opacity(0.8), orange] : [BrandPalette.shared.light, orange, BrandPalette.shared.deep]
    }
    @MainActor static func phase(_ kind: PhaseKind) -> Color {
        switch kind {
        case .jog: jog
        case .walk: walk
        case .warmUp, .coolDown: warmUp
        }
    }
    @MainActor static func phaseText(_ kind: PhaseKind) -> Color {
        switch kind {
        case .jog: accentText
        case .walk: walkText
        case .warmUp, .coolDown: warmUpText
        }
    }
    @MainActor static func routePhase(_ kind: PhaseKind) -> Color {
        !isSignature && (kind == .warmUp || kind == .coolDown) ? walk : phase(kind)
    }
    @MainActor static func phaseGlow(_ kind: PhaseKind) -> Color { isSignature ? phase(kind) : orange }
    @MainActor static func phaseGlowOpacity(_ kind: PhaseKind) -> Double {
        switch kind {
        case .jog: 0.38
        case .walk: isSignature ? 0.24 : 0.16
        case .warmUp, .coolDown: isSignature ? 0.30 : 0.11
        }
    }
    static let paceSlower = Color(hex: 0x2787D9)
    static let paceUsual = Color(hex: 0xD1D1D6)
    static let paceUnknown = Color.gray.opacity(0.5)
    // Original reward artwork retains its own colors.
    static let green = Color(hex: 0x34C759)
    static let blue = Color(hex: 0x2FB6FF)
    static let purple = Color(hex: 0x8E5CF5)
    static let cornerRadius = Radius.card
    static let sectionSpacing = Space.x24
    static let cardPadding = Space.x20
    static func canvas(_ scheme: ColorScheme) -> Color { .black }
    static func card(_ scheme: ColorScheme) -> Color { surface }
    @MainActor static func raised(_ scheme: ColorScheme) -> Color { elevated }
    @MainActor static func hairline(_ scheme: ColorScheme) -> Color { border }
    @MainActor static func positive(_ scheme: ColorScheme) -> Color { goal }
}

enum Space {
    static let x4: CGFloat = 4, x8: CGFloat = 8, x12: CGFloat = 12, x16: CGFloat = 16
    static let x20: CGFloat = 20, x24: CGFloat = 24, x32: CGFloat = 32
}
enum Radius {
    static let icon: CGFloat = 8, control: CGFloat = 16, card: CGFloat = 24
}
enum RunOpacity {
    static let disabled = 0.35
    static let upcoming = 0.35
    static let lockedArtwork = 0.55
    static let artworkTint = 0.16
    static let artworkBorder = 0.25
}
enum RunType {
    static let largeTitle = Font.largeTitle.bold()
    static let title = Font.title.bold()
    static let headline = Font.headline
    static let body = Font.body
    static let subheadline = Font.subheadline
    static let footnote = Font.footnote.weight(.medium)
    static let caption = Font.caption.weight(.medium)
    static let stat = Font.title.weight(.semibold)
}

// Compatibility components retain the not-yet-redesigned screens' geometry.
struct RunCard: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.emberNight) private var ember
    var padding: CGFloat? = nil
    var subdued = false
    var fill: Color? = nil
    @ViewBuilder func body(content: Content) -> some View {
        if ember {
            content.modifier(EmberCard(padding: padding ?? Space.x20, fill: fill))
        } else {
            content.padding(padding ?? 16).frame(maxWidth: .infinity, alignment: .leading)
                .background(fill ?? (subdued ? RunStyle.raised(scheme).opacity(0.35) : RunStyle.card(scheme)),
                            in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(RunStyle.hairline(scheme).opacity(subdued ? 0.4 : 1), lineWidth: 1))
                .shadow(color: .black.opacity(scheme == .dark || subdued ? 0 : 0.05), radius: 10, x: 0, y: 4)
        }
    }
}
extension View {
    func runCard(padding: CGFloat? = nil, subdued: Bool = false, fill: Color? = nil) -> some View {
        modifier(RunCard(padding: padding, subdued: subdued, fill: fill))
    }
}

struct Eyebrow: View {
    @Environment(\.emberNight) private var ember
    let text: String
    var color: Color = .secondary
    var body: some View {
        Text(ember ? text : text.uppercased()).font(RunType.caption).tracking(ember ? 0 : 1.4).foregroundStyle(color)
    }
}
struct SectionHeading: View {
    @Environment(\.emberNight) private var ember
    let title: String
    var detail: String? = nil
    var body: some View {
        HStack {
            Text(title).font(ember ? RunType.title : .title2.bold()).tracking(ember ? 0 : -0.5)
            Spacer()
            if let detail { Text(detail).font(RunType.caption).foregroundStyle(.secondary) }
        }
    }
}
struct PrimaryButton: View {
    @Environment(\.emberNight) private var ember
    let title: String
    var symbol = "arrow.up.right"
    var minimumHeight: CGFloat = 60
    let action: () -> Void
    @ViewBuilder var body: some View {
        if ember {
            Button(title, action: action).buttonStyle(PrimaryButtonStyle())
        } else {
            Button(action: action) {
                Text(title).font(.title3.weight(.semibold)).padding(.horizontal, 16)
                    .frame(maxWidth: .infinity).frame(minHeight: minimumHeight)
                    .foregroundStyle(.white).background(RunStyle.orange, in: Capsule())
            }.buttonStyle(.feedbackPlain)
        }
    }
}
struct MetricTile: View {
    @Environment(\.emberNight) private var ember
    let title: String
    let value: String
    let unit: String
    let compact: Bool
    let prominent: Bool
    @ScaledMetric(relativeTo: .title) private var numberSize = 32.0
    init(title: String, value: String, unit: String, compact: Bool = false, prominent: Bool = false) {
        self.title = title; self.value = value; self.unit = unit
        self.compact = compact; self.prominent = prominent
    }
    init(title: String, reading: String, compact: Bool = false, prominent: Bool = false) {
        let parts = reading.split(separator: " ", maxSplits: 1)
        self.init(title: title, value: parts.first.map(String.init) ?? "—",
                  unit: parts.count > 1 ? String(parts[1]) : "", compact: compact, prominent: prominent)
    }
    @ViewBuilder var body: some View {
        if ember { StatView(value: value, unit: unit, label: title) }
        else {
            let size = numberSize * (compact ? 0.8 : prominent ? 1.25 : 1)
            VStack(alignment: .leading, spacing: 4) {
                Text(value).font(.system(size: size, weight: .semibold)).tracking(-0.8)
                    .monospacedDigit().lineLimit(1).minimumScaleFactor(0.6).foregroundStyle(.primary)
                Text(unit.isEmpty ? " " : unit).font(.subheadline).foregroundStyle(.secondary)
                Text(title).font(.caption).foregroundStyle(.secondary).padding(.top, 4)
            }.frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .ignore).accessibilityLabel("\(title), \(value) \(unit)")
        }
    }
}
struct DemoBanner: View {
    @Environment(\.emberNight) private var ember
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: ember ? Space.x8 : 7) {
                Image(systemName: "square.stack")
                Text("Sample journey")
                Spacer()
                Text("Make it yours")
                Image(systemName: "arrow.right")
            }.font(ember ? RunType.caption : .caption)
                .padding(.horizontal, ember ? Space.x16 : 14).padding(.vertical, Space.x12)
                .foregroundStyle(.secondary)
                .background(ember ? AnyShapeStyle(RunStyle.elevated) : AnyShapeStyle(.primary.opacity(0.035)), in: Capsule())
        }.buttonStyle(.feedbackPlain)
    }
}
struct PageHeader: View {
    @Environment(\.emberNight) private var ember
    let title: String
    var subtitle: String? = nil
    var compact = false
    var action: (() -> Void)? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: ember ? Space.x12 : 10) {
            if !ember {
                HStack {
                    Text("EleRun").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                    Spacer()
                    if let action { headerAction(action) }
                }
            }
            VStack(alignment: .leading, spacing: Space.x4) {
                dateRow
                Text(title).font(compact ? .title2.bold() : RunType.largeTitle).tracking(ember ? 0 : compact ? -0.3 : -0.8)
                if let subtitle { Text(subtitle).font(compact ? .subheadline : .body.weight(.medium)).foregroundStyle(.secondary) }
            }
        }.padding(.top, Space.x12)
    }
    @ViewBuilder private var dateRow: some View {
        if ember {
            HStack {
                Eyebrow(text: Date().formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
                Spacer()
                if let action { headerAction(action) }
            }
        } else {
            Eyebrow(text: Date().formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
        }
    }
    @ViewBuilder private func headerAction(_ action: @escaping () -> Void) -> some View {
        if ember {
            GlassCircleButton(symbol: "checklist", accessibilityLabel: "Weekly check-in", action: action)
        } else {
            Button(action: action) {
                Image(systemName: "checklist").font(.body.weight(.semibold))
                    .frame(width: 46, height: 46).background(.ultraThinMaterial, in: Circle())
                    .overlay(Circle().strokeBorder(.primary.opacity(0.08), lineWidth: 0.5))
            }.buttonStyle(.feedbackPlain).accessibilityLabel("Weekly check-in")
        }
    }
}
struct IconBubble: View {
    @Environment(\.emberNight) private var ember
    let symbol: String
    var color: Color = RunStyle.orange
    var fill: AnyShapeStyle = AnyShapeStyle(.primary.opacity(0.035))
    var body: some View {
        Image(systemName: symbol).font(ember ? RunType.body : .system(size: 20))
            .foregroundStyle(ember ? RunStyle.primaryText : color)
            .frame(width: ember ? 30 : 42, height: ember ? 30 : 42)
            .background(ember ? AnyShapeStyle(RunStyle.elevated) : fill,
                        in: RoundedRectangle(cornerRadius: ember ? Radius.icon : 13, style: .continuous))
    }
}
struct CheckInPrompt: ViewModifier {
    @Environment(EleRunStore.self) private var store
    @Binding var presented: Bool
    @State private var alreadyDone = false
    @Binding var requested: Bool
    func body(content: Content) -> some View {
        content.onChange(of: requested) { _, value in
            guard value else { return }
            requested = false
            if store.currentCheckIn != nil { alreadyDone = true } else { presented = true }
        }.alert("You're checked in for this week", isPresented: $alreadyDone) {
            Button("View & edit") { presented = true }
            Button("Not now", role: .cancel) { }
        } message: { Text("Your answers are saved. Edit them?") }
    }
}
