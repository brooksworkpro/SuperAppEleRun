import SwiftUI

/// Merchandising only. Identity and prices still come from the existing store products.
@MainActor enum TipPresentation: Int, CaseIterable {
    case small, medium, large
    init?(productID: String) {
        guard let index = TipJarStore.productIDs.firstIndex(of: productID) else { return nil }
        self.init(rawValue: index)
    }
    var name: String {
        switch self { case .small: "Buy me a water"; case .medium: "Fuel my next run"; case .large: "Big fan" }
    }
    var detail: String {
        switch self { case .small: "A small thank-you"; case .medium: "A real boost"; case .large: "Go all in" }
    }
    var symbol: String {
        switch self { case .small: "drop.fill"; case .medium: "bolt.fill"; case .large: "star.fill" }
    }
    var tint: Color {
        switch self { case .small: RunStyle.goal; case .medium: RunStyle.orange; case .large: RunStyle.warmUp }
    }
    var ink: Color {
        switch self { case .small: RunStyle.positiveText; case .medium: RunStyle.accentText; case .large: RunStyle.warmUpText }
    }
}

struct ConfirmedTip: Identifiable {
    let id = UUID()
    let productID: String
    let price: String
    @MainActor var name: String { TipPresentation(productID: productID)?.name ?? "Tip" }
}

struct TipOptionCard: View {
    let tip: TipPresentation
    let price: String
    var purchasing = false
    @Environment(\.dynamicTypeSize) private var typeSize
    private var featured: Bool { tip == .medium }
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: tip.symbol).font(.title3.weight(.semibold)).foregroundStyle(tip.ink)
                .frame(width: 44, height: 44).background(tip.tint.opacity(0.16), in: RoundedRectangle(cornerRadius: 14))
                .accessibilityHidden(true)
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) { copy; pricePill }
            } else {
                copy
                Spacer(minLength: 0)
                pricePill
            }
        }.padding(.vertical, featured ? 8 : 0).frame(minHeight: featured ? 72 : 64)
            .emberCard(padding: 16, accentTop: featured)
            .overlay(RoundedRectangle(cornerRadius: Radius.card).strokeBorder(featured ? RunStyle.orange : .clear, lineWidth: 1.5))
            .shadow(color: featured ? RunStyle.orange.opacity(0.12) : .clear, radius: 20, y: 6)
            .contentShape(RoundedRectangle(cornerRadius: Radius.card))
    }
    private var copy: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(tip.name).font(RunType.headline).foregroundStyle(RunStyle.primaryText)
            Text(tip.detail).font(RunType.caption).foregroundStyle(RunStyle.secondaryText)
        }
    }
    private var pricePill: some View {
        HStack(spacing: 6) {
            if purchasing { ProgressView().tint(featured ? RunStyle.actionLabel : RunStyle.primaryText).accessibilityLabel("Confirming tip") }
            Text(price).font(RunType.subheadline.weight(.semibold)).fixedSize()
        }.foregroundStyle(featured ? RunStyle.actionLabel : RunStyle.primaryText)
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(featured ? RunStyle.orange : RunStyle.elevated, in: Capsule())
    }
}

struct TipHeart: View {
    var body: some View {
        Image(systemName: "heart.fill").font(.system(size: 52, weight: .medium))
            .foregroundStyle(LinearGradient(colors: [RunStyle.orange, Color(hex: 0xFF375F)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: 112, height: 112)
            .background(RadialGradient(colors: [RunStyle.orange.opacity(0.22), .clear], center: .center, startRadius: 10, endRadius: 56), in: Circle())
            .accessibilityHidden(true)
    }
}
