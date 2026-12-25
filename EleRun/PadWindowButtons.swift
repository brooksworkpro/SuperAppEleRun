import SwiftUI

extension View {
    /// On iPad the app runs in an iPhone-sized window, and iPadOS draws its own buttons over it:
    /// close, minimize and zoom at the top left, rotate at the bottom right, on the You tab.
    /// Add this once per presentation; everything in it, its tab bar too, stays clear of them.
    @ViewBuilder func clearOfPadWindowButtons() -> some View {
        if UIDevice.current.model == "iPad" { background(PadWindowButtonInsets()) } else { self }
    }
}

/// SwiftUI's own safe area changes don't reach a TabView's bar; the root controller's do.
private struct PadWindowButtonInsets: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> Controller { Controller() }
    func updateUIViewController(_ controller: Controller, context: Context) {}

    final class Controller: UIViewController {
        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            var root: UIViewController = self
            while let parent = root.parent { root = parent }
            root.additionalSafeAreaInsets = UIEdgeInsets(top: 28, left: 0, bottom: 52, right: 0)
        }
    }
}
