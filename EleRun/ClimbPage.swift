import SwiftUI

/// Where things stand over the scene before any scrolling, in points from the top safe area.
struct ClimbLayout: Equatable {
    /// The room between the top and bottom safe areas, and the top one's own height.
    var size: CGSize
    var statusBar: CGFloat
    /// The room at the left that belongs to the system: nothing, except on iPhone Duo.
    var leading: CGFloat = 0
    /// The panel, with nothing opened in it.
    var panel: CGFloat
    /// The lines over the number, with the room they need under them.
    var header: CGFloat
    /// The room under the panel.
    var gap = Self.gap

    static let gap: CGFloat = 16
    static let most: CGFloat = 60
    /// In the scene's 402 × 874 space: the panel never covers the number or the goal label.
    private static let clear: CGFloat = 392
    private static let number: (top: CGFloat, bottom: CGFloat) = (181, 337)

    /// The scene fills the page. In a window that's wider than it's tall (iPhone Duo, open) it keeps
    /// a phone's proportions in the middle, so the number and the panel still fit.
    var width: CGFloat { size.width > size.height ? size.height / Self.wideWindow : size.width }
    private static let wideWindow: CGFloat = 1.6
    /// The scene's left edge, on the page and in the window.
    private var side: CGFloat { (size.width - width) / 2 }
    var x: CGFloat { leading + side }

    var scale: CGFloat { width / 402 }
    private var room: CGFloat { size.height - gap - panel }
    /// On a short screen the scene moves up, as far as the lines over the number allow.
    var lift: CGFloat {
        let wanted = Self.clear * scale - statusBar - room
        let allowed = Self.number.top * scale - statusBar - header
        return max(0, min(Self.most, wanted, allowed))
    }
    var panelTop: CGFloat { max(room, onPage(Self.clear)) }
    var numberTop: CGFloat { onPage(Self.number.top) }
    var numberHeight: CGFloat { (Self.number.bottom - Self.number.top) * scale }
    var goal: CGPoint { CGPoint(x: side + 289 * scale, y: onPage(365)) }
    var summit: CGPoint {
        let summit = ClimbTrail.shared.summit
        return CGPoint(x: side + summit.x * scale, y: onPage(summit.y))
    }

    private func onPage(_ y: CGFloat) -> CGFloat { y * scale - lift - statusBar }
}

/// The climb on its own page: the welcome and the result screens. A still scene, a line or two
/// over the number, and one panel at the bottom. The page scrolls only when it doesn't fit.
struct ClimbPage<Heading: View, Summit: View, Panel: View>: View {
    let scene: ClimbScene
    /// What VoiceOver reads for the number; nil when it's only a picture.
    let label: String?
    var headingAtTop = false
    var sceneOpacity = 1.0
    @ViewBuilder let heading: Heading
    /// Decoration centered on the summit: a landing ring, particles.
    @ViewBuilder let summit: Summit
    @ViewBuilder let panel: Panel
    @State private var scroll = ClimbScroll()
    @State private var panelHeight: CGFloat = 300
    @State private var headingHeight: CGFloat = 44

    var body: some View {
        GeometryReader { geometry in
            let bottom = geometry.safeAreaInsets.bottom
            // Over a tab bar as on Today; otherwise down to the safe area, or a little above a plain edge.
            let layout = ClimbLayout(size: geometry.size, statusBar: geometry.safeAreaInsets.top,
                                     leading: geometry.safeAreaInsets.leading, panel: panelHeight,
                                     header: headingHeight + 22, gap: bottom > 60 ? ClimbLayout.gap : bottom > 0 ? 0 : 12)
            ScrollView {
                VStack(spacing: 0) {
                    top(layout)
                    panel.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { panelHeight = $0 }
                        .padding(.horizontal, Space.x12).padding(.bottom, layout.gap)
                }
                .onGeometryChange(for: CGFloat.self) { -$0.frame(in: .scrollView).minY } action: { scroll.moved(to: $0) }
            }
            .scrollBounceBehavior(.basedOnSize).scrollClipDisabled()
            .background { placed(layout).opacity(sceneOpacity).ignoresSafeArea() }
        }.emberScreen()
    }

    private func placed(_ layout: ClimbLayout) -> ClimbScene {
        var scene = scene
        scene.width = layout.width
        scene.x = layout.x
        scene.lift = layout.lift
        scene.scroll = scroll
        return scene
    }

    private func top(_ layout: ClimbLayout) -> some View {
        ZStack(alignment: .topLeading) {
            heading.frame(maxWidth: .infinity)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headingHeight = $0 }
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                // Clear of the short status bar on an iPhone with a Home button.
                .padding(.top, headingAtTop && layout.statusBar < 30 ? Space.x8 : 0)
                .frame(height: max(0, layout.numberTop - 22), alignment: headingAtTop ? .top : .bottom)
            Color.clear.frame(height: layout.numberHeight).contentShape(Rectangle())
                .accessibilityElement().accessibilityLabel(label ?? "").accessibilityHidden(label == nil)
                .padding(.horizontal, 48).padding(.top, max(0, layout.numberTop))
            summit.position(layout.summit).allowsHitTesting(false).accessibilityHidden(true)
        }.frame(width: layout.size.width, height: max(0, layout.panelTop), alignment: .topLeading)
            .accessibilityElement(children: .contain)
    }
}

/// The two lines over the number, where Today has them.
struct ClimbHeading: View {
    let title: String
    var detail: String? = nil
    var body: some View {
        VStack(spacing: 3) {
            Text(title).font(RunType.headline)
            // One line keeps its place, as if the second were there.
            Text(detail ?? " ").font(.subheadline).accessibilityHidden(detail == nil)
        }.foregroundStyle(RunStyle.primaryText).multilineTextAlignment(.center)
            .lineLimit(1).minimumScaleFactor(0.7).fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, Space.x24).shadow(color: .black.opacity(0.45), radius: 6)
    }
}
