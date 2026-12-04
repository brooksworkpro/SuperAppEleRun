import SwiftUI
import RevenueCat

struct TipJarView: View {
    @Environment(TipJarStore.self) private var tips
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            ScrollView {
                VStack(spacing: 24) {
                    introduction
                    content
                }
                .padding(24)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                reassurance
                    .padding(.horizontal, 24)
                    .padding(.vertical, 20)
                    .background(RunStyle.canvas(scheme))
            }
            .background(RunStyle.canvas(scheme))
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
            .task { await tips.prepare() }
        }
    }

    private var introduction: some View {
        VStack(spacing: 16) {
            Image(systemName: "lightbulb.max.fill")
                .font(.system(size: 36, weight: .medium))
                .foregroundStyle(RunStyle.orange)
                .frame(width: 88, height: 88)
                .background(RunStyle.orange.opacity(0.12), in: Circle())
                .accessibilityHidden(true)
            Text("Help keep the lights on.")
                .font(.title2.bold()).multilineTextAlignment(.center)
            Text("Optional tips support EleRun. All features stay free.")
                .font(.body).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 12)
    }

    @ViewBuilder private var content: some View {
        switch tips.notice {
        case .thanks:
            resultCard(title: "Thank you for your support.",
                       message: "Your tip is confirmed. It helps keep EleRun available to everyone.",
                       symbol: "heart.fill")
        case .pending:
            resultCard(title: "Waiting for Apple’s approval",
                       message: "Tip pending. Wait for Apple to finish; don’t retry.",
                       symbol: "clock")
        default:
            purchaseOptions
        }
    }

    private var purchaseOptions: some View {
        VStack(spacing: 12) {
            if case .problem(let message) = tips.notice {
                Label(message, systemImage: "exclamationmark.circle")
                    .font(.subheadline).foregroundStyle(.secondary)
                    .padding(16)
                    .background(RunStyle.card(scheme), in: RoundedRectangle(cornerRadius: 20))
            }
            if tips.isLoading {
                ProgressView("Checking the App Store…").padding(24)
            } else if tips.products.isEmpty {
                unavailable
            } else {
                ForEach(tips.products, id: \.productIdentifier) { product in
                    tipButton(product)
                }
                if !tips.hasAllAmounts {
                    Text("Some tip amounts aren’t available from the App Store right now.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func tipButton(_ product: StoreProduct) -> some View {
        Button {
            Task { await tips.purchase(product) }
        } label: {
            Text(product.localizedPriceString)
                .font(.title2.bold())
                .foregroundStyle(RunStyle.orange)
                .frame(maxWidth: .infinity, minHeight: 36)
                .overlay(alignment: .trailing) {
                    if tips.purchasingID == product.productIdentifier {
                        ProgressView().accessibilityLabel("Confirming tip")
                    }
                }
                .padding(RunStyle.cardPadding)
                .background(RunStyle.card(scheme), in: RoundedRectangle(cornerRadius: RunStyle.cornerRadius))
                .overlay(RoundedRectangle(cornerRadius: RunStyle.cornerRadius).strokeBorder(RunStyle.hairline(scheme), lineWidth: 1))
        }
        .buttonStyle(.feedbackPlain)
        .disabled(tips.isPurchasing || scenePhase != .active)
        .accessibilityLabel("\(product.localizedTitle), \(product.localizedPriceString), one-time tip")
        .accessibilityHint("Opens Apple’s purchase confirmation. Does not unlock features.")
        .accessibilityIdentifier(product.productIdentifier)
    }

    private var unavailable: some View {
        VStack(spacing: 14) {
            Label("Tips are unavailable right now", systemImage: "storefront")
                .font(.headline).multilineTextAlignment(.center)
            Text("The App Store hasn’t returned any tip options. You can try again later. Every feature is still free.")
                .font(.subheadline).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("Try again") { Task { await tips.load() } }
                .buttonStyle(.feedbackBordered)
                .disabled(scenePhase != .active)
                .accessibilityIdentifier("tips.retry")
        }
        .padding(22).frame(maxWidth: .infinity)
        .background(RunStyle.card(scheme), in: RoundedRectangle(cornerRadius: 24))
    }

    private func resultCard(title: String, message: String, symbol: String) -> some View {
        VStack(spacing: 14) {
            Image(systemName: symbol).font(.title).foregroundStyle(RunStyle.orange)
                .accessibilityHidden(true)
            Text(title).font(.headline).multilineTextAlignment(.center)
            Text(message).font(.subheadline).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("Done") { dismiss() }.buttonStyle(.feedbackProminent)
        }
        .padding(24).frame(maxWidth: .infinity)
        .background(RunStyle.card(scheme), in: RoundedRectangle(cornerRadius: 24))
        .accessibilityElement(children: .contain)
    }

    private var reassurance: some View {
        Text("All features free. Optional tips only.")
            .font(.caption)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
    }
}
