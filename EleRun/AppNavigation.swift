import SwiftUI

/// Shared escape control for focused flows that cover the main tabs.
struct AppBackButton: View {
    @Environment(\.dismiss) private var dismiss
    var action: (() -> Void)? = nil

    var body: some View {
        Button {
            if let action { action() } else { dismiss() }
        } label: {
            Label("Back", systemImage: "chevron.left")
                .labelStyle(.titleAndIcon)
                .foregroundStyle(RunStyle.primaryText)
                .minimumTapTarget()
        }
        .accessibilityIdentifier("navigation.back")
    }
}

extension View {
    /// Push optional, state-owned destinations without requiring journal models to be Hashable.
    func navigationPage<Item, Destination: View>(
        item: Binding<Item?>,
        @ViewBuilder destination: @escaping (Item) -> Destination
    ) -> some View {
        navigationDestination(isPresented: Binding(
            get: { item.wrappedValue != nil },
            set: { if !$0 { item.wrappedValue = nil } }
        )) {
            if let value = item.wrappedValue {
                destination(value)
                    .toolbar(.visible, for: .navigationBar, .tabBar)
            }
        }
    }
}

struct PersistentTabBar: ViewModifier {
    @ViewBuilder func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.tabBarMinimizeBehavior(.never)
        } else {
            content
        }
    }
}
