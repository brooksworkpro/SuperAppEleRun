import Foundation
import Observation
import StoreKit

/// Tips never participate in the journal, fitness estimates, rewards or access checks.
@MainActor @Observable
final class TipJarStore {
    static let productIDs = [
        "app.rork.7j5j2p2uu7hr0fcg8wx53.tip.small",
        "app.rork.7j5j2p2uu7hr0fcg8wx53.tip.medium",
        "app.rork.7j5j2p2uu7hr0fcg8wx53.tip.large"
    ]

    enum Notice: Equatable {
        case thanks, pending, problem(String)
    }

    private(set) var products: [Product] = []
    private(set) var isLoading = false
    private(set) var purchasingID: String?
    private(set) var notice: Notice?
    private(set) var confirmedTip: ConfirmedTip?
    private(set) var hasCompletedTipOnDevice = UserDefaults.standard.bool(forKey: "elerun.tipCompletedOnDevice-v1")
    private var playedThankYouIDs = Set<UUID>()

    func finishThankYou() {
        notice = nil
        confirmedTip = nil
    }

    func recordCompletedTip() {
        hasCompletedTipOnDevice = true
        UserDefaults.standard.set(true, forKey: "elerun.tipCompletedOnDevice-v1")
    }

    /// The moment may be reopened, but its motion and haptic play only once per purchase.
    func claimThankYouMoment(_ id: UUID) -> Bool {
        playedThankYouIDs.insert(id).inserted
    }

    var isPurchasing: Bool { purchasingID != nil }
    var hasAllAmounts: Bool { products.count == Self.productIDs.count }

    func prepare() async {
        guard !isPurchasing else { return }
        if notice != .thanks { notice = nil }
        await load()
    }

    func load() async {
        guard !isLoading, !isPurchasing else { return }
        isLoading = true
        defer { isLoading = false }
        let available = (try? await Product.products(for: Self.productIDs)) ?? []
        guard !Task.isCancelled else { return }
        products = Self.productIDs.compactMap { id in available.first { $0.id == id && $0.type == .consumable } }
    }

    func purchase(_ product: Product, _ buy: (Product) async throws -> Product.PurchaseResult) async {
        guard !isPurchasing, !isLoading, products.contains(where: { $0.id == product.id }) else { return }
        purchasingID = product.id
        notice = nil
        defer { purchasingID = nil }
        switch await PurchaseOutcome.of({ try await buy(product) }) {
        case .bought(let transaction):
            await transaction.finish()
            confirmedTip = ConfirmedTip(productID: product.id, price: product.displayPrice)
            recordCompletedTip()
            notice = .thanks
        case .cancelled: break // Cancelling Apple's confirmation is a normal, quiet exit.
        case .pending: notice = .pending
        case .restricted: notice = .problem(PurchaseOutcome.restrictedText)
        case .failed:
            notice = .problem("The App Store couldn’t confirm the tip. Check your connection and App Store purchases before trying again.")
        }
    }
}
