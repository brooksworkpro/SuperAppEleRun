import StoreKit

/// How one purchase through Apple's StoreKit ended, for the subscription and for tips.
enum PurchaseOutcome {
    case bought(Transaction), cancelled, pending, restricted, failed

    static let restrictedText = "Purchases are restricted. Check your App Store account and Screen Time settings."

    @MainActor static func of(_ purchase: () async throws -> Product.PurchaseResult) async -> PurchaseOutcome {
        do {
            switch try await purchase() {
            case .success(.verified(let transaction)): return .bought(transaction)
            case .userCancelled: return .cancelled
            case .pending: return .pending
            default: return .failed
            }
        } catch StoreKitError.userCancelled { return .cancelled
        } catch Product.PurchaseError.purchaseNotAllowed { return .restricted
        } catch { return .failed }
    }
}

/// From launch on: what Apple reports outside a purchase screen, such as renewals, refunds, Ask
/// to Buy approvals and purchases interrupted by the app closing.
@MainActor
func followAppStorePurchases(subscription: SubscriptionStore, tips: TipJarStore) async {
    for await result in Transaction.updates {
        guard case .verified(let transaction) = result else { continue }
        if TipJarStore.productIDs.contains(transaction.productID) { tips.recordCompletedTip() }
        else { await subscription.refresh() }
        await transaction.finish()
    }
}
