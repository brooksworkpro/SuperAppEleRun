import StoreKit
import SwiftUI

/// External support is disabled for this release in every storefront.
/// If re-enabled, retain the USA storefront check; native tips are unchanged.
struct ExternalSupportLink: View {
    private static let isEnabled = false
    @State private var allowed = false
    var body: some View {
        Group {
            if Self.isEnabled && allowed {
                Link(destination: URL(string: "https://www.buymeacoffee.com/elerun")!) {
                    SettingsRow(title: "Buy Me a Coffee", detail: "Support EleRun on the web", icon: "cup.and.saucer.fill", chevron: true)
                }
                .accessibilityIdentifier("tips.buyMeACoffee")
                .accessibilityHint("Opens the Buy Me a Coffee website. Does not unlock features.")
            }
        }
        .task {
            guard Self.isEnabled else { return }
            allowed = await Storefront.current?.countryCode == "USA"
            for await storefront in Storefront.updates {
                guard !Task.isCancelled else { return }
                allowed = storefront.countryCode == "USA"
            }
        }
    }
}
