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
    var hex: UInt32 { AppColorway.all.first { $0.name == name }?.hex ?? 0xFF6B2C }
    var accent: Color { Color(hex: hex) }
    var actionLabel: Color {
        Contrast.ratio(hex, 0x0B0B0C) >= Contrast.ratio(hex, 0xFFFFFF)
            ? Color(hex: 0x0B0B0C) : .white
    }
    var readableAccent: Color {
        Color(uiColor: UIColor { [hex] traits in
            UIColor(Color(hex: traits.userInterfaceStyle == .dark ? hex : Contrast.onWhite(hex)))
        })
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
    @MainActor static var orange: Color { BrandPalette.shared.accent }
    @MainActor static var accentText: Color { BrandPalette.shared.readableAccent }
    @MainActor static var actionLabel: Color { BrandPalette.shared.actionLabel }
    static let primaryText = Color.adaptive(dark: 0xF5F5F7, light: 0x111113)
    static let secondaryText = Color.adaptive(dark: 0xA1A1A6, light: 0x6E6E73)
    static let tertiaryText = Color(hex: 0x8E8E93)
    static let surface = Color.adaptive(dark: 0x121214, light: 0xFFFFFF)
    static let border = Color(uiColor: UIColor { traits in
        (traits.userInterfaceStyle == .dark ? UIColor.white : .black).withAlphaComponent(0.08)
    })
    static let elevated = Color.adaptive(dark: 0x1C1C1F, light: 0xE9E9EE)
    static let walk = Color.adaptive(dark: 0x4A5160, light: 0x8B94A6)
    static let graphite = Color.adaptive(dark: 0x2C2C30, light: 0xD9D9DE)
    static let green = Color(hex: 0x34C759)
    static let positiveText = Color.adaptive(dark: 0x4CD964, light: 0x1E8E3E)
    // Retained for data charts and original reward artwork, not interface accents.
    static let blue = Color(hex: 0x2FB6FF)
    static let purple = Color(hex: 0x8E5CF5)
    static let cornerRadius = Radius.card
    static let sectionSpacing = Space.x24
    static let cardPadding = Space.x20
    static func canvas(_ scheme: ColorScheme) -> Color { Color(hex: scheme == .dark ? 0x000000 : 0xF2F2F7) }
    static func card(_ scheme: ColorScheme) -> Color { surface }
    static func raised(_ scheme: ColorScheme) -> Color { elevated }
    static func hairline(_ scheme: ColorScheme) -> Color { (scheme == .dark ? Color.white : .black).opacity(0.08) }
    static func positive(_ scheme: ColorScheme) -> Color { positiveText }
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
