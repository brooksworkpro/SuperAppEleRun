import SwiftUI
import RevenueCat

struct TipJarView: View {
    @Environment(TipJarStore.self) private var tips
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    introduction
                    ExternalSupportLink()
                    content
                    reassurance
                }
                .padding(24)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            .background(RunStyle.canvas(scheme))
            .navigationTitle("Support EleRun")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.disabled(tips.isPurchasing)
                }
            }
            .interactiveDismissDisabled(tips.isPurchasing)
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
            Text("An optional tip helps cover development and running costs. Every feature stays free, whether you contribute or not.")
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
                       message: "Your tip is pending. There’s no need to try again while Apple finishes the request. You can keep using all of EleRun.",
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
                Text("Choose a one-time tip")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, alignment: .leading)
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
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(product.localizedTitle).font(.headline)
                    Text("One time").font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                if tips.purchasingID == product.productIdentifier {
                    ProgressView().accessibilityLabel("Confirming tip")
                } else {
                    Text(product.localizedPriceString)
                        .font(.headline).foregroundStyle(RunStyle.orange)
                }
            }
            .padding(20).frame(minHeight: 76)
            .foregroundStyle(.primary)
            .background(RunStyle.card(scheme), in: RoundedRectangle(cornerRadius: 22))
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
        VStack(alignment: .leading, spacing: 12) {
            Label("No subscription. No extra features or rewards.", systemImage: "checkmark.seal")
            Text("Apple handles checkout. RevenueCat processes purchase records; EleRun does not send your workout journal or Health data to RevenueCat.")
            Text("Tips support the developer, not a charity.")
        }
        .font(.caption).foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
