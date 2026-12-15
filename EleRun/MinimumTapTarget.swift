import SwiftUI

private struct MinimumTapTarget: ViewModifier {
    @State private var size: CGSize = .zero

    private var horizontal: CGFloat { max(0, 44 - size.width) / 2 }
    private var vertical: CGFloat { max(0, 44 - size.height) / 2 }

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
            .padding(.horizontal, horizontal)
            .padding(.vertical, vertical)
            .contentShape(Rectangle())
            .padding(.horizontal, -horizontal)
            .padding(.vertical, -vertical)
    }
}

extension View {
    /// Enlarge the label's hit shape to 44×44 without changing its layout or artwork.
    /// Apply after visible styling, inside the tappable control.
    func minimumTapTarget() -> some View { modifier(MinimumTapTarget()) }
    /// The same, for text buttons that stack at accessibility sizes: each then takes 44 points
    /// of its own, so neighboring tap areas never overlap.
    func stackedTapTarget(_ stacked: Bool) -> some View {
        frame(minHeight: stacked ? 44 : nil, alignment: .leading).minimumTapTarget()
    }
}
