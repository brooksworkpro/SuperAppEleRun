import SwiftUI

enum RunStyle {
    static let orange = Color(red: 1, green: 0.32, blue: 0.08)
    static let green = Color(red: 0.17, green: 0.77, blue: 0.55)
    static let blue = Color(red: 0.14, green: 0.67, blue: 0.93)
    static let purple = Color(red: 0.62, green: 0.42, blue: 0.91)
    static func canvas(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(white: 0.035) : Color(red: 0.965, green: 0.96, blue: 0.95)
    }
    static func card(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(white: 0.075) : .white
    }
    static func positive(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? green : Color(red: 0.02, green: 0.44, blue: 0.29)
    }
}

struct RunCard: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View {
        content.padding(20).background(RunStyle.card(scheme), in: RoundedRectangle(cornerRadius: 26))
            .overlay(RoundedRectangle(cornerRadius: 26).strokeBorder(.primary.opacity(0.055)))
    }
}

extension View {
    func runCard() -> some View { modifier(RunCard()) }
}

struct Eyebrow: View {
    let text: String
    var body: some View {
        Text(text.uppercased()).font(.caption.weight(.semibold))
            .tracking(1.6).foregroundStyle(.secondary)
    }
}

struct SectionHeading: View {
    let title: String
    var detail: String? = nil
    var body: some View {
        HStack {
            Text(title).font(.title2.weight(.bold))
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
            Text(title).font(.headline).frame(maxWidth: .infinity).padding(.vertical, 19)
                .foregroundStyle(.white).background(RunStyle.orange, in: Capsule())
                .shadow(color: RunStyle.orange.opacity(0.18), radius: 16, y: 5)
        }.buttonStyle(.plain)
    }
}

struct MetricTile: View {
    let title: String
    let value: String
    let unit: String
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Eyebrow(text: title)
            Text(value).font(.title2.bold()).monospacedDigit()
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
                Image(systemName: "sparkle")
                Text("Sample journey")
                Spacer()
                Text("Make it yours")
                Image(systemName: "arrow.right")
            }.font(.caption).padding(.horizontal, 14).padding(.vertical, 11)
                .foregroundStyle(.secondary).background(.primary.opacity(0.045), in: Capsule())
        }.buttonStyle(.plain)
    }
}

struct PageHeader: View {
    let title: String
    var subtitle: String? = nil
    var action: (() -> Void)? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("EleRun").font(.largeTitle.bold()).tracking(-1)
                Spacer()
                if let action {
                    Button(action: action) {
                        Image(systemName: "checklist").font(.title3)
                            .frame(width: 44, height: 44).background(.primary.opacity(0.08), in: Circle())
                    }.buttonStyle(.plain).accessibilityLabel("Weekly check-in")
                }
            }
            Eyebrow(text: Date().formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
            Text(title).font(.title.bold()).tracking(-0.6)
            if let subtitle { Text(subtitle).font(.subheadline).foregroundStyle(.secondary) }
        }.padding(.top, 8)
    }
}

struct IconBubble: View {
    let symbol: String
    var color: Color = RunStyle.orange
    var body: some View {
        Image(systemName: symbol).font(.title3).foregroundStyle(color)
            .frame(width: 42, height: 42).background(color.opacity(0.13), in: Circle())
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
