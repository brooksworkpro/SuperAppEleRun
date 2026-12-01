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
                    HStack(spacing: 12) {
                        Image(systemName: "cup.and.saucer.fill").font(.title3)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Buy Me a Coffee").font(.headline)
                            Text("Support EleRun on the web").font(.caption)
                        }
                        Spacer()
                        Image(systemName: "arrow.up.right").font(.caption.bold())
                    }.foregroundStyle(.primary).padding(18).frame(maxWidth: .infinity, minHeight: 72)
                        .background(Color(hex: 0xFFDD00).opacity(0.2), in: RoundedRectangle(cornerRadius: 20))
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
