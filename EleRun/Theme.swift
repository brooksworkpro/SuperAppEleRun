import SwiftUI
import Observation

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double((hex >> 16) & 255) / 255,
                  green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255, opacity: 1)
    }
}

@MainActor @Observable
final class BrandPalette {
    static let shared = BrandPalette()
    var name = "Ember"
    var accent: Color { AppColorway.all.first { $0.name == name }?.color ?? Color(hex: 0xFF5A1F) }
}

enum RunStyle {
    @MainActor static var orange: Color { BrandPalette.shared.accent }
    static let green = Color(hex: 0x34C98A)
    static let blue = Color(hex: 0x2FB6FF)
    static let purple = Color(hex: 0x8E5CF5)
    static let cornerRadius: CGFloat = 22
    static let sectionSpacing: CGFloat = 24
    static let cardPadding: CGFloat = 16
    static func canvas(_ scheme: ColorScheme) -> Color { Color(hex: scheme == .dark ? 0x0A0A0B : 0xF4F4F1) }
    static func card(_ scheme: ColorScheme) -> Color { scheme == .dark ? Color(hex: 0x161618) : .white }
    static func raised(_ scheme: ColorScheme) -> Color { Color(hex: scheme == .dark ? 0x222225 : 0xECECE7) }
    static func hairline(_ scheme: ColorScheme) -> Color { Color(hex: scheme == .dark ? 0x2A2A2E : 0xD8D8D1) }
    static func positive(_ scheme: ColorScheme) -> Color { scheme == .dark ? green : Color(hex: 0x087C4E) }
}

struct RunCard: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    var padding = RunStyle.cardPadding
    var subdued = false
    var fill: Color? = nil
    func body(content: Content) -> some View {
        let surface = fill ?? (subdued ? RunStyle.raised(scheme).opacity(0.35) : RunStyle.card(scheme))
        content.padding(padding).frame(maxWidth: .infinity, alignment: .leading)
            .background(surface, in: RoundedRectangle(cornerRadius: RunStyle.cornerRadius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: RunStyle.cornerRadius, style: .continuous)
                .strokeBorder(RunStyle.hairline(scheme).opacity(subdued ? 0.4 : 1), lineWidth: 1))
            .shadow(color: .black.opacity(scheme == .dark || subdued ? 0 : 0.05), radius: 10, x: 0, y: 4)
    }
}

extension View {
    func runCard(padding: CGFloat = RunStyle.cardPadding, subdued: Bool = false, fill: Color? = nil) -> some View {
        modifier(RunCard(padding: padding, subdued: subdued, fill: fill))
    }
}

struct Eyebrow: View {
    let text: String
    var color: Color = .secondary
    var body: some View {
        Text(text.uppercased()).font(.caption.weight(.semibold)).tracking(1.4).foregroundStyle(color)
    }
}

struct SectionHeading: View {
    let title: String
    var detail: String? = nil
    var body: some View {
        HStack {
            Text(title).font(.title2.bold()).tracking(-0.5)
            Spacer()
            if let detail { Text(detail).font(.caption).foregroundStyle(.secondary) }
        }
    }
}

struct PrimaryButton: View {
    let title: String
    var symbol = "arrow.up.right"
    var minimumHeight: CGFloat = 60
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(.title3.weight(.semibold)).padding(.horizontal, 16)
                .frame(maxWidth: .infinity).frame(minHeight: minimumHeight)
                .foregroundStyle(.white).background(RunStyle.orange, in: Capsule())
        }.buttonStyle(.feedbackPlain)
    }
}

struct MetricTile: View {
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

    var body: some View {
        let size = numberSize * (compact ? 0.8 : prominent ? 1.25 : 1)
        VStack(alignment: .leading, spacing: 4) {
            Text(value).font(.system(size: size, weight: .semibold))
                .tracking(-0.8).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                .foregroundStyle(.primary)
            Text(unit.isEmpty ? " " : unit).font(.subheadline).foregroundStyle(.secondary)
            Text(title).font(.caption).foregroundStyle(.secondary).padding(.top, 4)
                .fixedSize(horizontal: false, vertical: true)
        }.frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(title), \(value) \(unit)")
    }
}

struct SettingsRow: View {
    let title: String
    var detail: String? = nil
    let icon: String
    var chevron = false
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon).font(.body.weight(.medium)).foregroundStyle(.secondary)
                .frame(width: 32, height: 36).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.body.weight(.medium)).foregroundStyle(.primary)
                if let detail { Text(detail).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 4)
            if chevron { Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary) }
        }.frame(minHeight: 56).padding(.vertical, 6).contentShape(Rectangle())
    }
}

struct DemoBanner: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: "square.stack")
                Text("Sample journey")
                Spacer()
                Text("Make it yours")
                Image(systemName: "arrow.right")
            }.font(.caption).padding(.horizontal, 14).padding(.vertical, 12)
                .foregroundStyle(.secondary).background(.primary.opacity(0.035), in: Capsule())
        }.buttonStyle(.feedbackPlain)
    }
}

struct PageHeader: View {
    let title: String
    var subtitle: String? = nil
    var compact = false
    var action: (() -> Void)? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("EleRun").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                Spacer()
                if let action {
                    Button(action: action) {
                        Image(systemName: "checklist").font(.body.weight(.semibold))
                            .frame(width: 46, height: 46).background(.ultraThinMaterial, in: Circle())
                            .overlay(Circle().strokeBorder(.primary.opacity(0.08), lineWidth: 0.5))
                    }.buttonStyle(.feedbackPlain).accessibilityLabel("Weekly check-in")
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                Eyebrow(text: Date().formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
                Text(title).font(compact ? .title2.bold() : .largeTitle.bold()).tracking(compact ? -0.3 : -0.8)
                if let subtitle { Text(subtitle).font(compact ? .subheadline : .body.weight(.medium)).foregroundStyle(.secondary) }
            }
        }.padding(.top, 12)
    }
}

struct IconBubble: View {
    let symbol: String
    var color: Color = RunStyle.orange
    var fill: AnyShapeStyle = AnyShapeStyle(.primary.opacity(0.035))
    var body: some View {
        Image(systemName: symbol).font(.system(size: 20, weight: .regular)).foregroundStyle(color)
            .frame(width: 42, height: 42).background(fill, in: RoundedRectangle(cornerRadius: 13))
            .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(.primary.opacity(0.04), lineWidth: 0.5))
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
