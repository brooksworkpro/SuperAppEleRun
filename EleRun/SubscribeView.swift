import StoreKit
import SwiftUI

/// The paywall: in place of the tabs when someone's own plan has no subscription. Their data
/// stays theirs, so export, restore and erase work here too.
struct SubscribeView: View {
    static let termsURL = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
    @Environment(SubscriptionStore.self) private var subscription
    @Environment(EleRunStore.self) private var store
    @Environment(\.purchase) private var purchase
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var showsPrivacy = false
    @State private var exporting = false
    @State private var restoringFile = false
    @State private var erasing = false
    private var isBusy: Bool { subscription.isSubscribing || subscription.isRestoring }

    var body: some View {
        NavigationStack {
            // The largest text leaves no room for a pinned price, so there it scrolls with the page.
            FirstRunPage { content } actions: { if !typeSize.isAccessibilitySize { actions } }
                .navigationDestination(isPresented: $showsPrivacy) { PrivacyPolicyView() }
        }
        .task { await subscription.loadOffer() }
        .journalExport(isPresented: $exporting)
        .journalRestore(isPresented: $restoringFile)
        .eraseAllData(isPresented: $erasing)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 20) {
            FirstRunHeading(title: subscription.record == nil ? "Your plan is ready" : "Welcome back",
                            subtitle: subscription.record == nil ? "Subscribe to start it."
                                : "Your plan, workouts and awards are still here. Subscribe to carry on.")
            if typeSize.isAccessibilitySize { actions }
            VStack(alignment: .leading, spacing: 18) {
                feature("A plan to lower your cardio age", "Adjusted after every session.",
                        icon: "calendar", tint: RunStyle.orange, ink: RunStyle.accentText)
                feature("A coach for every interval", "Recorded voices that work offline.",
                        icon: "waveform", tint: RunStyle.warmUp, ink: RunStyle.warmUpText)
                feature("iPhone and Apple Watch", "Route, pace, climb and heart rate.",
                        icon: "applewatch", tint: RunStyle.goal, ink: RunStyle.positiveText)
                feature("Fitness checks", "Tests that update your cardio age.",
                        icon: "gauge.with.dots.needle.67percent", tint: RunStyle.orange, ink: RunStyle.accentText)
                feature("Private", "Your data stays on your devices.",
                        icon: "lock", tint: RunStyle.warmUp, ink: RunStyle.warmUpText)
            }.emberCard()
            if let offer = subscription.offer {
                Text(offer.terms()).font(.footnote).foregroundStyle(RunStyle.secondaryText)
                    .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("subscribe.terms")
            }
            links
        }
    }

    private func feature(_ title: String, _ detail: String, icon: String, tint: Color, ink: Color) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon).font(.system(size: 15, weight: .semibold)).foregroundStyle(ink)
                .frame(width: 34, height: 34).background(tint.opacity(0.16), in: RoundedRectangle(cornerRadius: 10))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(RunType.headline)
                Text(detail).font(RunType.subheadline).foregroundStyle(RunStyle.secondaryText)
            }.fixedSize(horizontal: false, vertical: true)
        }.accessibilityElement(children: .combine)
    }

    private var links: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(spacing: 0))
        return VStack(alignment: .leading, spacing: 0) {
            layout {
                Button { Task { await subscription.restore() } } label: { link("Restore purchases") }
                    .accessibilityIdentifier("subscribe.restore").disabled(isBusy)
                if !typeSize.isAccessibilitySize { Spacer(minLength: 12) }
                Menu {
                    Button("Export backup file", systemImage: "square.and.arrow.up") { exporting = true }
                    Button("Restore from file", systemImage: "arrow.down.doc") { restoringFile = true }
                    Button("Erase all data and start over", systemImage: "trash", role: .destructive) { erasing = true }
                } label: { link("Your data") }.accessibilityIdentifier("subscribe.data")
            }
            layout {
                Link(destination: Self.termsURL) { link("Terms of Use") }
                if !typeSize.isAccessibilitySize { Spacer(minLength: 12) }
                Button { showsPrivacy = true } label: { link("Privacy Policy") }.accessibilityIdentifier("subscribe.privacy")
            }
        }.buttonStyle(.plain)
    }
    private func link(_ title: String) -> some View {
        Text(title).font(.footnote.weight(.semibold)).foregroundStyle(RunStyle.accentText)
            .frame(minHeight: 44).contentShape(Rectangle())
    }

    private var actions: some View {
        VStack(spacing: 12) {
            if subscription.isRestoring {
                ProgressView("Checking your purchases…")
            } else if let notice = subscription.notice {
                Text(notice).font(.footnote).foregroundStyle(RunStyle.accentText).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("subscribe.notice")
            }
            if let offer = subscription.offer {
                VStack(spacing: 2) {
                    Text(offer.priceText).font(.title2.bold())
                    Text([offer.trialText, "Cancel anytime"].compactMap { $0 }.joined(separator: " · "))
                        .font(.subheadline).foregroundStyle(RunStyle.secondaryText)
                }.multilineTextAlignment(.center).accessibilityElement(children: .combine)
                    .accessibilityIdentifier("subscribe.price")
                Button { Task { await subscription.subscribe { try await purchase($0) } } } label: {
                    if subscription.isSubscribing { ProgressView().tint(RunStyle.actionLabel) } else { Text(offer.buttonTitle).multilineTextAlignment(.center) }
                }.buttonStyle(PrimaryButtonStyle()).disabled(isBusy).accessibilityIdentifier("subscribe.start")
            } else if subscription.isLoadingOffer {
                ProgressView("Checking the App Store…").frame(minHeight: 52)
            } else {
                Text("The App Store isn’t answering. Check your connection, then try again.")
                    .font(.footnote).foregroundStyle(RunStyle.secondaryText).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Try again") { Task { await subscription.loadOffer() } }
                    .buttonStyle(SecondaryButtonStyle()).accessibilityIdentifier("subscribe.retry")
            }
        }.tint(RunStyle.secondaryText)
    }
}
