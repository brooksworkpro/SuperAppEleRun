import SwiftUI
import RevenueCat

struct TipJarView: View {
    @Environment(TipJarStore.self) private var tips
    @Environment(EleRunStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            if tips.notice == .thanks, let tip = tips.confirmedTip {
                TipThankYouView(tip: tip, firstName: store.displayName.split(whereSeparator: \.isWhitespace).first.map(String.init) ?? "",
                                claimMoment: { tips.claimThankYouMoment(tip.id) }, done: { tips.finishThankYou(); dismiss() })
            } else {
                jar
            }
        }.navigationTitle("").navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
            .task { await tips.prepare() }
    }
    private var jar: some View {
        ScrollView {
            VStack(spacing: 24) {
                introduction
                content
                // Large text would fill half the screen if it stayed at the bottom.
                if typeSize.isAccessibilitySize { reassurance }
            }.padding(24).frame(maxWidth: 560).frame(maxWidth: .infinity)
                .background(alignment: .top) { AmbientGlow() }
        }.safeAreaInset(edge: .bottom, spacing: 0) {
            if !typeSize.isAccessibilitySize {
                reassurance.padding(.horizontal, 24).padding(.vertical, 20).background(RunStyle.canvas(scheme))
            }
        }.emberScreen()
    }
    private var introduction: some View {
        VStack(spacing: 16) {
            TipHeart()
            Text("Support EleRun").font(.largeTitle.bold()).multilineTextAlignment(.center)
            Text("EleRun is free for every step. A tip helps keep it that way.")
                .font(RunType.subheadline).foregroundStyle(RunStyle.secondaryText)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }.padding(.top, 12)
    }
    @ViewBuilder private var content: some View {
        switch tips.notice {
        case .pending:
            resultCard(title: "Waiting for Apple’s approval",
                       message: "Tip pending. Wait for Apple to finish; don’t retry.", symbol: "clock")
        default: purchaseOptions
        }
    }
    private var purchaseOptions: some View {
        VStack(spacing: 12) {
            if case .problem(let message) = tips.notice {
                Label(message, systemImage: "exclamationmark.circle")
                    .font(RunType.subheadline).foregroundStyle(RunStyle.secondaryText).emberCard()
            }
            if tips.isLoading {
                ProgressView("Checking the App Store…").padding(24)
            } else if tips.products.isEmpty {
                unavailable
            } else {
                ForEach(tips.products, id: \.productIdentifier) { product in tipButton(product) }
                if !tips.hasAllAmounts {
                    Text("Some tip amounts aren’t available from the App Store right now.")
                        .font(RunType.caption).foregroundStyle(RunStyle.secondaryText)
                }
            }
        }
    }
    @ViewBuilder private func tipButton(_ product: StoreProduct) -> some View {
        if let presentation = TipPresentation(productID: product.productIdentifier) {
            Button { Task { await tips.purchase(product) } } label: {
                TipOptionCard(tip: presentation, price: product.localizedPriceString,
                              purchasing: tips.purchasingID == product.productIdentifier)
            }.buttonStyle(.plain)
                .disabled(tips.isPurchasing || scenePhase != .active)
                .accessibilityLabel("\(presentation.name), \(product.localizedPriceString), one-time tip")
                .accessibilityHint("Opens Apple’s purchase confirmation. Does not unlock features.")
                .accessibilityIdentifier(product.productIdentifier)
        }
    }
    private var unavailable: some View {
        VStack(spacing: 14) {
            Label("Tips are unavailable right now", systemImage: "storefront")
                .font(.headline).multilineTextAlignment(.center)
            Text("The App Store hasn’t returned any tip options. You can try again later. Every feature is still free.")
                .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Button("Try again") { Task { await tips.load() } }
                .buttonStyle(.feedbackBordered).disabled(scenePhase != .active).accessibilityIdentifier("tips.retry")
        }.emberCard()
    }
    private func resultCard(title: String, message: String, symbol: String) -> some View {
        VStack(spacing: 14) {
            Image(systemName: symbol).font(RunType.title).foregroundStyle(RunStyle.primaryText).accessibilityHidden(true)
            Text(title).font(.headline).multilineTextAlignment(.center)
            Text(message).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Button("Done") { dismiss() }.buttonStyle(.feedbackProminent)
        }.emberCard().accessibilityElement(children: .contain)
    }
    private var reassurance: some View {
        Text("One-time tips through the App Store. No subscription. Every feature stays free.")
            .font(RunType.caption).foregroundStyle(RunStyle.secondaryText)
            .multilineTextAlignment(.center).frame(maxWidth: .infinity)
    }
}
