import Foundation
import Observation
import RevenueCat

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

    private(set) var products: [StoreProduct] = []
    private(set) var isLoading = false
    private(set) var purchasingID: String?
    private(set) var notice: Notice?
    private(set) var confirmedTip: ConfirmedTip?
    private(set) var hasCompletedTipOnDevice = UserDefaults.standard.bool(forKey: "elerun.tipCompletedOnDevice-v1")
    private var playedThankYouIDs = Set<UUID>()
    private let historyObserver = TipHistoryObserver()

    func finishThankYou() {
        notice = nil
        confirmedTip = nil
    }

    private func recordCompletedTip() {
        hasCompletedTipOnDevice = true
        UserDefaults.standard.set(true, forKey: "elerun.tipCompletedOnDevice-v1")
    }

    /// The moment may be reopened, but its motion and haptic play only once per purchase.
    func claimThankYouMoment(_ id: UUID) -> Bool {
        playedThankYouIDs.insert(id).inserted
    }

    var isPurchasing: Bool { purchasingID != nil }
    var hasAllAmounts: Bool { products.count == Self.productIDs.count }

    init() {
        // Public, app-specific SDK key. No Apple credentials belong in the app.
        let configuration = Configuration.builder(withAPIKey: "appl_nTupEqYfAkjYTIMZyiNTyndEztc")
            .with(storeKitVersion: .storeKit2)
            .with(deviceIdentifierCollectionMode: .functional)
            .with(diagnosticsEnabled: false)
            .with(networkTimeout: 15)
            .build()
        Purchases.logLevel = .error
        Purchases.configure(with: configuration)
        // RevenueCat handles verification and unfinished transactions, including
        // approvals arriving after relaunch. No parallel entitlement system is used.
        historyObserver.didConfirmTip = { [weak self] in self?.recordCompletedTip() }
        Purchases.shared.delegate = historyObserver
        Task {
            if let info = try? await Purchases.shared.customerInfo() { historyObserver.inspect(info) }
        }
    }

    func prepare() async {
        guard !isPurchasing else { return }
        if notice != .thanks { notice = nil }
        await load()
    }

    func load() async {
        guard !isLoading, !isPurchasing else { return }
        isLoading = true
        defer { isLoading = false }
        let available = await Purchases.shared.products(Self.productIDs)
        guard !Task.isCancelled else { return }
        products = Self.productIDs.compactMap { id in
            available.first { $0.productIdentifier == id && $0.productType == .consumable }
        }
    }

    func purchase(_ product: StoreProduct) async {
        guard !isPurchasing, !isLoading,
              products.contains(where: { $0.productIdentifier == product.productIdentifier }),
              Self.productIDs.contains(product.productIdentifier),
              product.productType == .consumable else { return }
        purchasingID = product.productIdentifier
        notice = nil
        defer { purchasingID = nil }
        do {
            let result = try await Purchases.shared.purchase(product: product)
            guard !result.userCancelled else { return }
            guard result.transaction != nil else {
                notice = .problem("The tip has not been confirmed. Check your App Store purchase history before trying again.")
                return
            }
            confirmedTip = ConfirmedTip(productID: product.productIdentifier, price: product.localizedPriceString)
            recordCompletedTip()
            notice = .thanks
        } catch ErrorCode.purchaseCancelledError {
            // Cancelling Apple's confirmation is a normal, quiet exit.
        } catch ErrorCode.paymentPendingError {
            notice = .pending
        } catch ErrorCode.purchaseNotAllowedError {
            notice = .problem("Purchases restricted. Check your App Store account and Screen Time settings.")
        } catch ErrorCode.storeProblemError {
            notice = .problem("The App Store could not complete the tip. Check your Apple Account and purchase history before trying again.")
        } catch {
            notice = .problem("Tip unconfirmed. Check your connection and App Store purchases before retrying.")
        }
    }
}
