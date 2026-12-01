import SwiftUI

enum RunStyle {
    static let orange = Color(red: 1, green: 0.47, blue: 0.20)
    static let green = Color(red: 0.77, green: 0.94, blue: 0.55)
    static let blue = Color(red: 0.49, green: 0.72, blue: 1)
    static let purple = Color(red: 0.76, green: 0.60, blue: 1)
    static func canvas(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 0.045, green: 0.05, blue: 0.06) : Color(red: 0.96, green: 0.95, blue: 0.93)
    }
    static func card(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 0.09, green: 0.10, blue: 0.115) : .white
    }
    static func positive(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? green : Color(red: 0.22, green: 0.40, blue: 0.10)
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
        Text(text.uppercased()).font(.system(.caption2, design: .monospaced, weight: .semibold))
            .tracking(2).foregroundStyle(.secondary)
    }
}

struct SectionHeading: View {
    let title: String
    var detail: String? = nil
    var body: some View {
        HStack {
            Text(title).font(.title3.weight(.bold))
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
            HStack {
                Text(title).font(.headline)
                Spacer()
                Image(systemName: symbol).font(.headline)
            }
            .foregroundStyle(Color.black).padding(18)
            .background(RunStyle.orange, in: RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
    }
}

struct MetricTile: View {
    let title: String
    let value: String
    let unit: String
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Eyebrow(text: title)
            Text(value).font(.system(.title2, design: .rounded, weight: .bold)).monospacedDigit()
            Text(unit).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

struct DemoBanner: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: "sparkle")
                Text("Sample journey").fontWeight(.medium)
                Spacer()
                Text("Make it yours")
                Image(systemName: "arrow.right")
            }
            .font(.caption).padding(.horizontal, 14).padding(.vertical, 11)
            .foregroundStyle(.primary.opacity(0.8))
            .background(.primary.opacity(0.045), in: Capsule())
        }
        .buttonStyle(.plain)
    }
}
