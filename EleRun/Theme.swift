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
    static func canvas(_ scheme: ColorScheme) -> Color { Color(hex: scheme == .dark ? 0x0A0A0B : 0xF4F4F1) }
    static func card(_ scheme: ColorScheme) -> Color { scheme == .dark ? Color(hex: 0x161618) : .white }
    static func raised(_ scheme: ColorScheme) -> Color { Color(hex: scheme == .dark ? 0x222225 : 0xECECE7) }
    static func hairline(_ scheme: ColorScheme) -> Color { Color(hex: scheme == .dark ? 0x2A2A2E : 0xE2E2DC) }
    static func positive(_ scheme: ColorScheme) -> Color { scheme == .dark ? green : Color(hex: 0x087C4E) }
}

struct RunCard: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View {
        content.padding(20).frame(maxWidth: .infinity, alignment: .leading)
            .background(RunStyle.card(scheme), in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(RunStyle.hairline(scheme).opacity(0.7), lineWidth: 0.5))
    }
}

extension View {
    func runCard() -> some View { modifier(RunCard()) }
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
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(.system(size: 19, weight: .semibold))
                .frame(maxWidth: .infinity).frame(minHeight: 60)
                .foregroundStyle(.white).background(RunStyle.orange, in: Capsule())
        }.buttonStyle(.feedbackPlain)
    }
}

struct MetricTile: View {
    let title: String
    let value: String
    let unit: String
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Eyebrow(text: title)
            Text(value).font(.title2.weight(.medium)).tracking(-0.5).monospacedDigit()
            Text(unit).font(.caption).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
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
    var action: (() -> Void)? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("EleRun").font(.largeTitle.bold())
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
                Text(title).font(.title.bold()).tracking(-0.5)
                if let subtitle { Text(subtitle).font(.body).foregroundStyle(.secondary) }
            }
        }.padding(.top, 12)
    }
}

struct IconBubble: View {
    let symbol: String
    var color: Color = RunStyle.orange
    var body: some View {
        Image(systemName: symbol).font(.system(size: 20, weight: .regular)).foregroundStyle(color)
            .frame(width: 42, height: 42).background(.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 13))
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
        } message: { Text("Your answers are saved. Would you like to change them?") }
    }
}
