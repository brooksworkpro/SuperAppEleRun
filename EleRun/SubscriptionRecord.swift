import Foundation
import StoreKit

/// The subscription as Apple's records on this phone last showed it. The latest one is kept, so
/// a launch without a connection starts from it.
struct SubscriptionRecord: Codable, Equatable, Sendable {
    /// The end of the trial, or of the period already paid for.
    var ends: Date
    var isTrial = false
    /// Apple plans to renew it at `ends`.
    var renews = false
    /// Set while Apple retries a failed payment and keeps the subscription open.
    var graceEnds: Date?

    /// A phone hears about a renewal only when it's online, so a few days without a connection
    /// never lock out someone who is paying.
    static let renewalGrace: TimeInterval = 3 * 86_400
    /// The Apple Watch hears about it only when EleRun has run on the iPhone.
    static let watchGrace: TimeInterval = 35 * 86_400

    var accessEnds: Date { max(graceEnds ?? ends, renews ? ends + Self.renewalGrace : ends) }
    var watchAccessEnds: Date { renews ? ends + Self.watchGrace : accessEnds }
    func hasAccess(at now: Date = .now) -> Bool { now < accessEnds }

    /// You › Subscription.
    func status(at now: Date = .now) -> String {
        let day = ends.formatted(.dateTime.month(.abbreviated).day())
        if graceEnds != nil { return "Payment needed" }
        if now >= ends { return "Waiting for renewal" }
        if !renews { return "Ends \(day)" }
        return isTrial ? "Trial until \(day)" : "Renews \(day)"
    }
    func note(at now: Date = .now) -> String {
        let day = (graceEnds ?? ends).formatted(.dateTime.month(.wide).day())
        if graceEnds != nil { return "Apple couldn’t take your payment. Update your payment method by \(day) to keep EleRun." }
        if now >= ends { return "EleRun hasn’t heard from the App Store about your renewal yet." }
        if !renews { return "You won’t be charged again." }
        return isTrial ? "Your first payment is on \(day). Cancel at least 24 hours before that and you pay nothing."
                       : "Your next payment is on \(day). Cancel at least 24 hours before that to stop it."
    }
}

extension SubscriptionRecord {
    /// What Apple says comes after the latest period.
    enum Renewal: Equatable {
        /// The period just ended, or the phone is offline: Apple hasn't said yet.
        case unknown
        case on, off
        /// The payment failed. Apple keeps trying, and may keep the subscription open meanwhile.
        case failed(graceEnds: Date?)
    }

    init(starts: Date, ends: Date, isTrial: Bool, renewal: Renewal, last: SubscriptionRecord?, now: Date = .now) {
        self.init(ends: ends, isTrial: isTrial)
        switch renewal {
        case .on: renews = true
        case .off: break
        case .unknown: if let last, last.ends == ends { self = last } else { renews = last?.renews ?? true }
        case .failed(let graceEnds):
            // A period that wasn't paid for ends where it starts.
            if ends > now { self.ends = starts }
            self.graceEnds = graceEnds
        }
    }

    /// Nil when Apple's records on this phone have no EleRun subscription.
    static func latest(for productID: String, last: SubscriptionRecord?) async -> SubscriptionRecord? {
        guard case .verified(let transaction)? = await Transaction.latest(for: productID) else { return nil }
        return await read(transaction, last: last)
    }

    static func read(_ transaction: Transaction, last: SubscriptionRecord?) async -> SubscriptionRecord? {
        guard let ends = transaction.expirationDate else { return nil }
        if let refunded = transaction.revocationDate { return SubscriptionRecord(ends: min(refunded, ends)) }
        return SubscriptionRecord(starts: transaction.purchaseDate, ends: ends,
                                  isTrial: transaction.offerType == .introductory,
                                  renewal: await renewal(of: transaction), last: last)
    }

    private static func renewal(of transaction: Transaction) async -> Renewal {
        guard let status = await transaction.subscriptionStatus, case .verified(let info) = status.renewalInfo else { return .unknown }
        if info.isInBillingRetry { return .failed(graceEnds: info.gracePeriodExpirationDate) }
        if info.expirationReason != nil { return .off }
        return status.state == .expired ? .unknown : info.willAutoRenew ? .on : .off
    }
}

/// What the App Store offers this person right now, in the words of the welcome and the paywall.
struct SubscriptionOffer: Equatable, Sendable {
    struct Length: Equatable, Sendable {
        enum Unit: String, Sendable { case day, week, month, year }
        var count: Int
        var unit: Unit

        init(_ count: Int, _ unit: Unit) {
            // The App Store may report a week as 7 days.
            let weeks = unit == .day && count > 0 && count.isMultiple(of: 7)
            self.count = weeks ? count / 7 : count
            self.unit = weeks ? .week : unit
        }
        /// "week", "3 days"
        var text: String { count == 1 ? unit.rawValue : "\(count) \(unit.rawValue)s" }
        func end(from start: Date, calendar: Calendar = .current) -> Date {
            let component: Calendar.Component = switch unit {
            case .day: .day
            case .week: .weekOfYear
            case .month: .month
            case .year: .year
            }
            return calendar.date(byAdding: component, value: count, to: start) ?? start
        }
    }
    /// "$2.99", from the App Store in the person's own currency.
    var price: String
    var period: Length
    /// Nil once this Apple Account has used its trial.
    var trial: Length?

    var priceText: String { "\(price) \(period.count == 1 ? "a" : "every") \(period.text)" }
    var trialText: String? { trial.map { "First \($0.text) free" } }
    /// With a hyphen that never breaks across lines.
    var buttonTitle: String { trial.map { "Start \($0.count)\u{2011}\($0.unit.rawValue) trial" } ?? "Subscribe" }
    var summary: String { trialText.map { "\($0), then \(priceText)." } ?? "\(priceText)." }
    /// Everything Apple asks an app to say before someone subscribes.
    func terms(from now: Date = .now) -> String {
        let renewal = "renews automatically for \(priceText), charged to your Apple Account, until you cancel"
        guard let trial else { return "EleRun Monthly \(renewal). Cancel in Settings at least 24 hours before it renews." }
        let day = trial.end(from: now).formatted(.dateTime.month(.wide).day())
        return "EleRun Monthly starts with a trial until \(day), then \(renewal). "
            + "Cancel in Settings at least 24 hours before the trial ends and you pay nothing."
    }
}
