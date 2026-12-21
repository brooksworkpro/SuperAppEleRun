import SwiftUI

/// Separate from the live clock so a one-second tick doesn't repaint the mountain.
struct WatchExpeditionCard: View, Equatable {
    let peak: ExpeditionPeak
    let expedition: WatchLink.Expedition
    @Environment(\.dynamicTypeSize) private var typeSize

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.peak == rhs.peak && lhs.expedition == rhs.expedition
    }

    private var separateTitle: Bool { typeSize >= .xLarge }

    var body: some View {
        VStack(spacing: 2) {
            if separateTitle { title }
            ExpeditionScene(peak: peak, progress: expedition.fraction)
                .equatable()
                .padding(.top, separateTitle ? 0 : 5)
                .background(Color.black)
                .overlay(alignment: .top) {
                    if !separateTitle {
                        LinearGradient(stops: [.init(color: .black, location: 0.16), .init(color: .clear, location: 1)],
                                       startPoint: .top, endPoint: .bottom)
                            .frame(height: 32)
                        title.padding(.top, 2)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
            Text(expedition.headline)
                .font(.system(.title3, design: .rounded, weight: .bold))
                .monospacedDigit().foregroundStyle(WatchTheme.primaryText)
                .minimumScaleFactor(0.76)
                .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
            Text(expedition.detail)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(expedition.state == .saved ? WatchTheme.secondaryText : WatchTheme.emberText)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Virtual summit \(peak.position) of \(ExpeditionPeak.allCases.count), \(peak.name)")
        .accessibilityValue("\(expedition.headline). \(expedition.detail)")
    }

    private var title: some View {
        Text(peak.name)
            .font(.system(.footnote, design: .rounded, weight: .bold))
            .foregroundStyle(.white)
            .lineLimit(separateTitle ? nil : 1)
            .minimumScaleFactor(0.78)
            .padding(.horizontal, 6)
    }
}
