import Foundation
import Observation
import StoreKit

/// The monthly subscription, through Apple's StoreKit alone. Access comes from Apple's records on
/// this phone, so it also works without a connection.
@MainActor @Observable
final class SubscriptionStore {
    static let shared = SubscriptionStore()
    static let productID = "app.rork.7j5j2p2uu7hr0fcg8wx53.monthly"
    private static let key = "elerun.subscription-v1"

    private(set) var record: SubscriptionRecord?
    private(set) var offer: SubscriptionOffer?
    private(set) var isLoadingOffer = false
    private(set) var isSubscribing = false
    private(set) var isRestoring = false
    /// What went wrong, or what the person is waiting for.
    private(set) var notice: String?
    /// The paywall stands in place of the tabs (`RootView`).
    private(set) var isLocked = false
    @ObservationIgnored private var product: Product?
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        record = defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(SubscriptionRecord.self, from: $0) }
    }

    var hasAccess: Bool { record?.hasAccess() == true }
    /// Reminders and the widget reach no further than this. Nil while the subscription renews.
    var planEnds: Date? {
        guard let record, record.hasAccess() else { return .distantPast }
        return record.renews ? nil : record.accessEnds
    }

    /// Closes unless the person has access. `RootView` decides when that may happen.
    func lock() { isLocked = !hasAccess }

    /// Reads Apple's records again: at launch, on return to the app and after any change.
    func refresh() async {
        keep(await SubscriptionRecord.latest(for: Self.productID, last: record))
    }

    func loadOffer() async {
        guard !isLoadingOffer else { return }
        isLoadingOffer = true
        defer { isLoadingOffer = false }
        guard let found = try? await Product.products(for: [Self.productID]).first,
              let subscription = found.subscription, let period = SubscriptionOffer.Length(subscription.subscriptionPeriod)
        else { return }
        var trial: SubscriptionOffer.Length?
        if let intro = subscription.introductoryOffer, intro.paymentMode == .freeTrial, await subscription.isEligibleForIntroOffer {
            trial = SubscriptionOffer.Length(intro.period)
        }
        product = found
        offer = SubscriptionOffer(price: found.displayPrice, period: period, trial: trial)
    }

    func subscribe(_ buy: (Product) async throws -> Product.PurchaseResult) async {
        guard let product, !isSubscribing, !isRestoring else { return }
        isSubscribing = true
        notice = nil
        defer { isSubscribing = false }
        switch await PurchaseOutcome.of({ try await buy(product) }) {
        case .bought(let transaction):
            keep(await SubscriptionRecord.read(transaction, last: record))
            await transaction.finish()
        case .cancelled: break
        case .pending: notice = "Waiting for approval. EleRun opens as soon as Apple confirms it."
        case .restricted: notice = PurchaseOutcome.restrictedText
        case .failed:
            await refresh()
            if !hasAccess { notice = "The App Store couldn’t confirm your subscription. Check your connection, then try again." }
        }
    }

    /// Asks the App Store again, for a new phone or a purchase that isn't showing.
    func restore() async {
        guard !isSubscribing, !isRestoring else { return }
        isRestoring = true
        notice = nil
        defer { isRestoring = false }
        do {
            try await AppStore.sync()
            await refresh()
            if !hasAccess { notice = "No active EleRun subscription was found for this Apple Account." }
        } catch StoreKitError.userCancelled {
            // Closing Apple's sign-in is a normal, quiet exit.
        } catch {
            await refresh()
            if !hasAccess { notice = "The App Store couldn’t be reached. Check your connection, then try again." }
        }
    }

    /// Nothing found keeps the last known record, which still ends on its own date.
    private func keep(_ found: SubscriptionRecord?) {
        if let found, found != record {
            record = found
            defaults.set(try? JSONEncoder().encode(found), forKey: Self.key)
        }
        guard hasAccess else { return }
        isLocked = false
        notice = nil
    }
}

private extension SubscriptionOffer.Length {
    init?(_ period: Product.SubscriptionPeriod) {
        switch period.unit {
        case .day: self.init(period.value, .day)
        case .week: self.init(period.value, .week)
        case .month: self.init(period.value, .month)
        case .year: self.init(period.value, .year)
        @unknown default: return nil
        }
    }
}
