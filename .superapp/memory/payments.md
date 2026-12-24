# Subscription and tips

Everything uses Apple's StoreKit 2. No RevenueCat, no other third-party tool, no server (owner, December 24, 2026).

## The subscription
- Owner decision (December 24, 2026): EleRun is a $2.99 monthly subscription with a one-week trial. Tips stay. Nothing in the app or the store text calls EleRun or a feature free; the word is only for the trial, next to the price.
- App Store Connect: group `EleRun`, product `app.rork.7j5j2p2uu7hr0fcg8wx53.monthly` (EleRun Monthly, 1 month, $2.99), introductory offer Free for 1 week. The app shows whatever price and trial the App Store returns and never writes them out. The first subscription is submitted together with an app version.
- `SubscriptionRecord` is what Apple's records on the phone last showed: the end, whether it's the trial, whether it renews, and a billing grace end. `SubscriptionStore` keeps the latest one in UserDefaults (`elerun.subscription-v1`; not in the journal or backups) and reads Apple's again at launch, on return to the app and after any change. Nothing found keeps the last one, which still ends on its own date.
  - Access: until the end; 3 more days when it was due to renew and the phone hasn't heard yet; until the grace end when Apple allows one after a failed payment. A failed payment without a grace period, an expiry, a refund: no access. Go by Apple's renewal status, not the last transaction's end date: an unpaid month can be listed as a transaction.
  - `planEnds` limits reminders and the widget: nothing past the end of a subscription that won't renew.
  - The Apple Watch gets `watchAccessEnds` with its other settings (35 days of grace, because it hears only through the iPhone). It gates starting on the watch alone; a workout under way always finishes and saves.
- `followAppStorePurchases` (from app init) is the one `Transaction.updates` listener, for the subscription and tips.
- Lock: `RootView` shows `SubscribeView` in place of the tabs when someone has their own plan and no access. It locks at launch, on return (after reading Apple's records), when the first plan is saved and when a check closes; never during a workout, its review or a check (`lockIfNeeded`). Starting a workout or a check also asks. Links, the widget and the shortcut stop at the paywall.
- The sample stays open so anyone, App Review included, can look around. Its workout screen says “Set up your own plan to start”.
- Paywall: “Your plan is ready” or “Welcome back”; what's included; the price as the largest number, the trial next to it; the full renewal terms; Restore purchases, Your data (export, restore, erase), Terms of Use (Apple's standard EULA) and Privacy Policy. The welcome names the price before setup. At accessibility text sizes the price and button scroll with the page.
- Checks: `SubscriptionTests` holds the rules in memory. Apple's test store (StoreKitTest) can't be used inside the app's own tests, because the app talks to the App Store at launch; use it from a UI test or a separate host. It lists a declined Ask to Buy request as a purchase, which the App Store never does.

## Tips
- Three one-time consumables, unchanged IDs bundleID + `.tip.small/.medium/.large` (never old Pro), at the App Store's own prices. They unlock nothing. Cancelled, unavailable, pending or unconfirmed is not success. Cards and thank-you: design.md.
- One-time ask: only Done on the just-saved session that completes the first qualifying Monday–Sunday week, using app weekInterval, TrainingHistory completion threshold and distinct planned-workout days versus saved schedule, ignoring feelings. Never demo/active/prior completed device tip/repeat. Optional preferences.tipAskShown backs up; device latches suppress repeats. Medium sheet Leave a tip opens the native jar; Not now/swipe finishes normal summary dismissal.
- Replace the blank review screenshots with real screens before submission.
- The external tip link, its view, switch and settings row were permanently removed. Do not restore an external tip link in any storefront.
