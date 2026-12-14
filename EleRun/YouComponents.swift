import SwiftUI

/// Compact, token-aware settings rows, with room to grow for accessibility text.
struct YouRow: View {
    let title: String
    var value: String? = nil
    /// Secondary line under the title, for status that belongs to the action itself.
    var subtitle: String? = nil
    let icon: String
    var tint: Color = RunStyle.orange
    var ink: Color = RunStyle.accentText
    var chevron = true
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 14, weight: .semibold))
                .foregroundStyle(ink).frame(width: 30, height: 30)
                .background(tint.opacity(0.16), in: RoundedRectangle(cornerRadius: 9))
                .accessibilityHidden(true)
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) { titleText; valueText }
                Spacer(minLength: 0)
            } else {
                titleText
                Spacer(minLength: 8)
                valueText.multilineTextAlignment(.trailing)
            }
            if chevron {
                Image(systemName: "chevron.right").font(.caption2.weight(.semibold))
                    .foregroundStyle(RunStyle.tertiaryText).accessibilityHidden(true)
            }
        }.frame(minHeight: 52).contentShape(Rectangle())
            .accessibilityElement(children: .combine)
    }
    private var titleText: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(RunType.subheadline).foregroundStyle(RunStyle.primaryText)
            if let subtitle { Text(subtitle).font(RunType.caption).foregroundStyle(RunStyle.secondaryText) }
        }
    }
    @ViewBuilder private var valueText: some View {
        if let value { Text(value).font(RunType.caption).foregroundStyle(RunStyle.secondaryText) }
    }
}

struct YouGroup<Content: View>: View {
    let title: String
    var footer: String? = nil
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(RunType.footnote).foregroundStyle(RunStyle.secondaryText).padding(.leading, 4)
            VStack(spacing: 0) { content }
                .padding(.horizontal, 16).emberCard(padding: 0)
            if let footer {
                Text(footer).font(RunType.caption).foregroundStyle(RunStyle.secondaryText).padding(.horizontal, 4)
            }
        }
    }
}

struct YouControlsPage: View {
    enum Content { case coach }
    let content: Content
    var body: some View {
        List {
            switch content {
            case .coach: CoachVoiceSection()
            }
        }.emberList().emberScreen()
            .navigationTitle("Voice coach")
            .navigationBarTitleDisplayMode(.inline).toolbar(.visible, for: .navigationBar)
    }
}
