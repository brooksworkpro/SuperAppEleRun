import SwiftUI

extension View {
    /// On iPad the app runs in an iPhone-sized window, and iPadOS draws its own buttons over it:
    /// close, minimize and zoom at the top left, full screen and rotate at the bottom right.
    /// `emberScreen()` keeps the bottom of every screen and sheet clear of them. Add the top only
    /// where no navigation bar shows: iPadOS moves a bar's own buttons aside.
    @ViewBuilder func clearOfPadWindowButtons(_ edge: VerticalEdge) -> some View {
        if UIDevice.current.model == "iPad" { background(PadWindowButtonInset(edge: edge)) } else { self }
    }
}

/// SwiftUI's own safe area changes don't reach a TabView's bar; the root controller's do.
private struct PadWindowButtonInset: UIViewControllerRepresentable {
    let edge: VerticalEdge
    func makeUIViewController(context: Context) -> Controller { Controller(edge: edge) }
    func updateUIViewController(_ controller: Controller, context: Context) {}

    final class Controller: UIViewController {
        let edge: VerticalEdge
        init(edge: VerticalEdge) { self.edge = edge; super.init(nibName: nil, bundle: nil) }
        required init?(coder: NSCoder) { nil }
        override func viewIsAppearing(_ animated: Bool) {
            super.viewIsAppearing(animated)
            var root: UIViewController = self
            while let parent = root.parent { root = parent }
            if edge == .top { root.additionalSafeAreaInsets.top = 36 } else { root.additionalSafeAreaInsets.bottom = 52 }
        }
    }
}
