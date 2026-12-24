import Foundation
import Testing
@testable import EleRun

/// Who gets in, for how long, and what the paywall and You say about it. In memory: Apple's
/// answers are written out here, so nothing is ever bought or asked.
@MainActor @Suite enum SubscriptionTests {
    typealias Days = ReminderTests
    static let start = Days.date(2026, 12, 24, 16)
    static let trialEnd = Days.date(2026, 12, 31, 16)
    static let nextEnd = Days.date(2027, 1, 31, 16)
    static let day: TimeInterval = 86_400

    static func record(_ renewal: SubscriptionRecord.Renewal, starts: Date = start, ends: Date = trialEnd, isTrial: Bool = true,
                       last: SubscriptionRecord? = nil, now: Date = start) -> SubscriptionRecord {
        SubscriptionRecord(starts: starts, ends: ends, isTrial: isTrial, renewal: renewal, last: last, now: now)
    }

    // MARK: Access

    @Test static func trialAndRenewal() {
        let trial = record(.on)
        #expect(trial == SubscriptionRecord(ends: trialEnd, isTrial: true, renews: true))
        #expect(trial.hasAccess(at: start) && trial.hasAccess(at: trialEnd))
        // A phone without a connection hears about the renewal late: 3 more days, then the paywall.
        #expect(trial.accessEnds == trialEnd + 3 * day)
        #expect(!trial.hasAccess(at: trialEnd + 3 * day))
        // The watch hears about it only through the iPhone.
        #expect(trial.watchAccessEnds == trialEnd + 35 * day)
    }

    @Test static func cancelledEndsOnItsDay() {
        let cancelled = record(.off)
        #expect(!cancelled.renews && cancelled.accessEnds == trialEnd && cancelled.watchAccessEnds == trialEnd)
        #expect(cancelled.hasAccess(at: trialEnd - 1) && !cancelled.hasAccess(at: trialEnd))
    }

    @Test static func failedPayment() {
        // Apple's records list the unpaid month: it ends where it starts.
        let unpaid = record(.failed(graceEnds: nil), starts: trialEnd, ends: nextEnd, isTrial: false, now: trialEnd + 60)
        #expect(unpaid == SubscriptionRecord(ends: trialEnd) && !unpaid.hasAccess(at: trialEnd + 60))
        // The same when only the last paid period is listed.
        #expect(!record(.failed(graceEnds: nil), now: trialEnd + 60).hasAccess(at: trialEnd + 60))
        // With a grace period, open until it's over.
        let graceEnds = trialEnd + 16 * day
        let grace = record(.failed(graceEnds: graceEnds), starts: trialEnd, ends: nextEnd, isTrial: false, now: trialEnd + 60)
        #expect(grace.accessEnds == graceEnds && grace.watchAccessEnds == graceEnds && !grace.renews)
        #expect(grace.hasAccess(at: graceEnds - 1) && !grace.hasAccess(at: graceEnds))
    }

    @Test static func notHeardYetKeepsWhatWasKnown() {
        // The period just ended and Apple hasn't said what came next: nobody who pays is locked out.
        #expect(record(.unknown, last: record(.on), now: trialEnd + 60) == record(.on))
        #expect(record(.unknown, last: record(.off), now: trialEnd + 60) == record(.off))
        // A new period, read offline.
        #expect(record(.unknown, starts: trialEnd, ends: nextEnd, isTrial: false, last: record(.on)).renews)
        #expect(!record(.unknown, starts: trialEnd, ends: nextEnd, isTrial: false, last: record(.off)).renews)
        // Nothing known at all, and long over.
        let old = record(.unknown, starts: start - 90 * day, ends: start - 60 * day)
        #expect(old.renews && !old.hasAccess(at: start))
    }

    // MARK: The store

    /// The saved format, written out: a changed one would lock people out after an update.
    static func store(_ json: String?) throws -> SubscriptionStore {
        let name = "SubscriptionTests-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        defaults.set(json.map { Data($0.utf8) }, forKey: "elerun.subscription-v1")
        let store = SubscriptionStore(defaults: defaults)
        defaults.removePersistentDomain(forName: name)
        return store
    }
    static func seconds(_ days: Double) -> Double { (Date.now + days * day).timeIntervalSinceReferenceDate }

    @Test static func opensAndLocks() throws {
        let never = try store(nil)
        #expect(never.record == nil && !never.hasAccess && never.planEnds == .distantPast && !never.isLocked)
        never.lock()
        #expect(never.isLocked)

        let renewing = try store("{\"ends\":\(seconds(5)),\"isTrial\":true,\"renews\":true}")
        renewing.lock()
        #expect(renewing.hasAccess && !renewing.isLocked && renewing.planEnds == nil && renewing.record?.isTrial == true)

        let ending = try store("{\"ends\":\(seconds(5)),\"isTrial\":false,\"renews\":false}")
        ending.lock()
        #expect(!ending.isLocked && ending.planEnds == ending.record?.ends)

        let late = try store("{\"ends\":\(seconds(-2)),\"isTrial\":false,\"renews\":true}")
        #expect(late.hasAccess && late.planEnds == nil)

        let over = try store("{\"ends\":\(seconds(-4)),\"isTrial\":false,\"renews\":true}")
        over.lock()
        #expect(over.isLocked && over.planEnds == .distantPast)

        let grace = try store("{\"ends\":\(seconds(-4)),\"graceEnds\":\(seconds(6)),\"isTrial\":false,\"renews\":false}")
        #expect(grace.hasAccess && grace.planEnds == grace.record?.graceEnds)
        #expect(try !store("not a record").hasAccess)
    }

    // MARK: Days ahead

    @Test static func remindersAndWidgetStopWithTheSubscription() throws {
        // A Monday, Wednesday, Friday runner whose subscription ends Friday, December 4 at 4 PM.
        let end = Days.date(2026, 12, 4, 16)
        func list(before end: Date?) -> [UpcomingDay] { UpcomingDays.list(Days.runner(), before: end, now: Days.morning) }
        #expect(Days.offsets(list(before: end)) == [0, 2, 4])
        #expect(list(before: nil) == Days.list(Days.runner()) && list(before: .distantPast).isEmpty)

        func widget(before end: Date?) -> WidgetSnapshot? {
            WidgetSnapshot(state: Days.runner(), upcoming: list(before: end), cardioAge: 51, isEstimate: false, nextCheck: nil,
                           before: end, now: Days.morning)
        }
        let ending = try #require(widget(before: end))
        #expect(ending.state(on: Days.date(2026, 12, 4)) == .session(name: "Walk & jog", minutes: 30))
        #expect(ending.state(on: Days.date(2026, 12, 5)) == .openApp)
        #expect(widget(before: .distantPast) == nil)
    }

    // MARK: Words

    @Test static func offerWords() {
        let trial = SubscriptionOffer(price: "$2.99", period: .init(1, .month), trial: .init(7, .day))
        // The App Store may report the week as 7 days.
        #expect(trial == SubscriptionOffer(price: "$2.99", period: .init(1, .month), trial: .init(1, .week)))
        #expect(trial.priceText == "$2.99 a month" && trial.trialText == "First week free")
        #expect(trial.buttonTitle == "Start 1\u{2011}week trial" && trial.summary == "First week free, then $2.99 a month.")
        #expect(trial.terms(from: start) == "EleRun Monthly starts with a trial until December 31, then renews automatically "
            + "for $2.99 a month, charged to your Apple Account, until you cancel. Cancel in Settings at least 24 hours "
            + "before the trial ends and you pay nothing.")

        let used = SubscriptionOffer(price: "2,99 €", period: .init(1, .month), trial: nil)
        #expect(used.trialText == nil && used.buttonTitle == "Subscribe" && used.summary == "2,99 € a month.")
        #expect(used.terms(from: start) == "EleRun Monthly renews automatically for 2,99 € a month, charged to your "
            + "Apple Account, until you cancel. Cancel in Settings at least 24 hours before it renews.")

        let other = SubscriptionOffer(price: "$5", period: .init(3, .month), trial: .init(3, .day))
        #expect(other.priceText == "$5 every 3 months" && other.trialText == "First 3 days free")
        #expect(other.buttonTitle == "Start 3\u{2011}day trial")
    }

    @Test static func rowWords() {
        #expect(record(.on).status(at: start) == "Trial until Dec 31")
        #expect(record(.on).note(at: start).hasPrefix("Your first payment is on December 31."))
        let paid = record(.on, starts: trialEnd, ends: nextEnd, isTrial: false)
        #expect(paid.status(at: trialEnd) == "Renews Jan 31" && paid.note(at: trialEnd).hasPrefix("Your next payment is on January 31."))
        #expect(record(.off).status(at: start) == "Ends Dec 31" && record(.off).note(at: start) == "You won’t be charged again.")
        #expect(record(.on).status(at: trialEnd + day) == "Waiting for renewal")
        let grace = record(.failed(graceEnds: trialEnd + 16 * day), starts: trialEnd, ends: nextEnd, isTrial: false, now: trialEnd + 60)
        #expect(grace.status(at: trialEnd + day) == "Payment needed")
        #expect(grace.note(at: trialEnd + day).contains("by January 16"))
    }
}
