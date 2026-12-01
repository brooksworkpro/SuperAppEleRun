import SwiftUI

enum RunStyle {
    static let orange = Color(red: 1, green: 0.32, blue: 0.08)
    static let green = Color(red: 0.17, green: 0.77, blue: 0.55)
    static let blue = Color(red: 0.14, green: 0.67, blue: 0.93)
    static let purple = Color(red: 0.62, green: 0.42, blue: 0.91)
    static func canvas(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 0.027, green: 0.030, blue: 0.034) : Color(red: 0.969, green: 0.971, blue: 0.973)
    }
    static func card(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 0.066, green: 0.072, blue: 0.080) : .white
    }
    static func positive(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? green : Color(red: 0.02, green: 0.44, blue: 0.29)
    }
}

struct RunCard: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View {
        content.padding(22).background(RunStyle.card(scheme), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(.primary.opacity(0.06), lineWidth: 0.7))
    }
}

extension View {
    func runCard() -> some View { modifier(RunCard()) }
}

struct Eyebrow: View {
    let text: String
    var body: some View {
        Text(text.uppercased()).font(.caption2.weight(.medium))
            .tracking(1.8).foregroundStyle(.secondary)
    }
}

struct SectionHeading: View {
    let title: String
    var detail: String? = nil
    var body: some View {
        HStack {
            Text(title).font(.title2.weight(.semibold)).tracking(-0.5)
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
            Text(title).font(.headline).frame(maxWidth: .infinity).padding(.vertical, 18)
                .foregroundStyle(.black).background(RunStyle.orange, in: Capsule())
        }.buttonStyle(.plain)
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
        }.frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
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
        }.buttonStyle(.plain)
    }
}

struct PageHeader: View {
    let title: String
    var subtitle: String? = nil
    var action: (() -> Void)? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("EleRun").font(.largeTitle.weight(.semibold)).tracking(-1.2)
                Spacer()
                if let action {
                    Button(action: action) {
                        Image(systemName: "checklist").font(.body.weight(.regular))
                            .frame(width: 44, height: 44).background(.primary.opacity(0.04), in: Circle())
                            .overlay(Circle().strokeBorder(.primary.opacity(0.08), lineWidth: 0.7))
                    }.buttonStyle(.plain).accessibilityLabel("Weekly check-in")
                }
            }
            Eyebrow(text: Date().formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
            Text(title).font(.title.weight(.medium)).tracking(-0.8)
            if let subtitle { Text(subtitle).font(.subheadline).foregroundStyle(.secondary).lineSpacing(3) }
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
