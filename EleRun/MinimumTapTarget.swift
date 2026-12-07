import SwiftUI

private struct MinimumTapTarget: ViewModifier {
    func body(content: Content) -> some View {
        content.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
    }
}

extension View {
    /// Apply after a label's artwork/background, inside the tappable control.
    func minimumTapTarget() -> some View { modifier(MinimumTapTarget()) }
}
