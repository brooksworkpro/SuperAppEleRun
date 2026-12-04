import StoreKit
import SwiftUI

/// External purchase calls-to-action are available without an entitlement in the US storefront.
/// Keep native tips everywhere; do not infer storefront from device region or language.
struct ExternalSupportLink: View {
    @State private var allowed = false
    var body: some View {
        Group {
            if allowed {
                Link(destination: URL(string: "https://www.buymeacoffee.com/elerun")!) {
                    SettingsRow(title: "Buy Me a Coffee", detail: "Support EleRun on the web", icon: "cup.and.saucer.fill", chevron: true)
                }
                .accessibilityIdentifier("tips.buyMeACoffee")
                .accessibilityHint("Opens the Buy Me a Coffee website. Does not unlock features.")
            }
        }
        .task {
            allowed = await Storefront.current?.countryCode == "USA"
            for await storefront in Storefront.updates {
                guard !Task.isCancelled else { return }
                allowed = storefront.countryCode == "USA"
            }
        }
    }
}
