import SwiftUI

/// The dark glass panels over the climb. Solid where the words must never soften (a safety
/// hold) and with Reduce Transparency.
struct ClimbPanel: ViewModifier {
    static let radius: CGFloat = 34
    var solid = false
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Self.radius, style: .continuous)
        content.padding(Space.x20).frame(maxWidth: .infinity, alignment: .leading)
            .modifier(Surface(solid: solid || reduceTransparency, shape: shape))
            .overlay(shape.strokeBorder(.white.opacity(0.12), lineWidth: 1).allowsHitTesting(false))
    }

    private struct Surface: ViewModifier {
        let solid: Bool
        let shape: RoundedRectangle
        @ViewBuilder func body(content: Content) -> some View {
            if solid {
                content.background(RunStyle.surface, in: shape)
            } else if #available(iOS 26, *) {
                content.glassEffect(.regular.tint(Color(hex: 0x0E070B).opacity(0.6)), in: shape)
            } else {
                content.background { shape.fill(.ultraThinMaterial).overlay(shape.fill(.black.opacity(0.5))) }
            }
        }
    }
}

extension View {
    func climbPanel(solid: Bool = false) -> some View { modifier(ClimbPanel(solid: solid)) }
}

/// A small dark capsule straight on the scene.
struct ClimbCapsule<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        content.font(.subheadline.weight(.semibold)).foregroundStyle(RunStyle.primaryText).lineLimit(1)
            .padding(.horizontal, 11).frame(minHeight: 27)
            .background(.black.opacity(0.55), in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(0.12), lineWidth: 1))
    }
}

/// The 56-tall main button, on the climb screens only.
struct ClimbButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(RunType.headline).foregroundStyle(RunStyle.actionLabel)
            .multilineTextAlignment(.center)
            .padding(.horizontal, Space.x16).padding(.vertical, Space.x12)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background {
                Capsule().fill(RunStyle.orange)
                    .overlay(Capsule().fill(LinearGradient(colors: [.white.opacity(0.2), .clear, .black.opacity(0.06)],
                                                           startPoint: .top, endPoint: .bottom)))
            }
            .shadow(color: enabled ? RunStyle.orange.opacity(0.35) : .clear, radius: 18, y: 6)
            .opacity(enabled ? 1 : RunOpacity.disabled)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .contentShape(Capsule())
    }
}

/// Its quieter neighbor: View workout, Go again, Start an extra workout.
struct ClimbQuietButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.subheadline.weight(.semibold)).foregroundStyle(RunStyle.primaryText)
            .multilineTextAlignment(.center)
            .padding(.horizontal, Space.x12).padding(.vertical, Space.x8)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(.white.opacity(0.13), in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(0.12), lineWidth: 1))
            .opacity(enabled ? 1 : RunOpacity.disabled)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .contentShape(Capsule())
    }
}

/// A panel's title, a little smaller than a page title.
struct ClimbTitle: View {
    let text: String
    var color = RunStyle.primaryText
    @ScaledMetric(relativeTo: .title2) private var size = 24.0
    init(_ text: String, color: Color = RunStyle.primaryText) {
        self.text = text
        self.color = color
    }
    var body: some View {
        Text(text).font(.system(size: size, weight: .bold)).foregroundStyle(color)
            .fixedSize(horizontal: false, vertical: true)
    }
}

extension RunStyle {
    /// Quieter text over the scene and its glass, where secondaryText falls below 4.5:1.
    static let climbText = Color.white.opacity(0.82)
    /// Colored text on the glass, lightened where needed to keep 4.5:1 on the lightest the glass
    /// gets behind words, measured under all four skies.
    @MainActor static func onGlass(_ color: Color) -> Color {
        Color(hex: Contrast.onDark(color.hex, background: 0x41384A))
    }
}
