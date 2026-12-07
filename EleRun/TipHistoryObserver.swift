import Foundation
import RevenueCat

/// Only suppresses future asks after RevenueCat reports a completed tip.
/// Purchase verification, pending transactions and finishing remain RevenueCat's responsibility.
@MainActor
final class TipHistoryObserver: NSObject, PurchasesDelegate {
    var didConfirmTip: (() -> Void)?

    func inspect(_ info: CustomerInfo) {
        if info.nonSubscriptions.contains(where: { TipJarStore.productIDs.contains($0.productIdentifier) }) {
            didConfirmTip?()
        }
    }

    nonisolated func purchases(_ purchases: Purchases, receivedUpdated customerInfo: CustomerInfo) {
        Task { @MainActor [weak self] in self?.inspect(customerInfo) }
    }
}
