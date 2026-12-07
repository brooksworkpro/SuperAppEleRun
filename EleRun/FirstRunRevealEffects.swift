import SwiftUI

private struct FirstRunLandingFrame: Sendable {
    var glow = 0.0
    var travel = 0.0
    var particleOpacity = 0.0
    var ring = 0.0
    var ringOpacity = 0.0
}

/// Geometry is shared with the dial. Decorations remain behind its text;
/// the mask admits the outward burst while stopping at the dial's bottom edge.
struct FirstRunRevealEffects: View {
    let age: Double
    let goalZone: Bool
    let landed: Bool
    let finalState: Bool
    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            if finalState {
                FirstRunLandingDrawing(width: width, age: age, goalZone: goalZone, frame: FirstRunLandingFrame(glow: 0.55))
            } else {
                Color.clear.keyframeAnimator(initialValue: FirstRunLandingFrame(), trigger: landed) { _, frame in
                    FirstRunLandingDrawing(width: width, age: age, goalZone: goalZone, frame: frame)
                } keyframes: { _ in
                    KeyframeTrack(\.glow) {
                        CubicKeyframe(1, duration: 0.12)
                        CubicKeyframe(0.55, duration: 0.88)
                    }
                    KeyframeTrack(\.travel) { CubicKeyframe(1, duration: 0.9) }
                    KeyframeTrack(\.particleOpacity) {
                        MoveKeyframe(1)
                        LinearKeyframe(0, duration: 0.9)
                    }
                    KeyframeTrack(\.ring) { CubicKeyframe(1, duration: 1.1) }
                    KeyframeTrack(\.ringOpacity) {
                        MoveKeyframe(0.75)
                        LinearKeyframe(0, duration: 1.1)
                    }
                }
            }
        }
        .padding(EdgeInsets(top: 80, leading: 80, bottom: 0, trailing: 80))
        .mask(Rectangle())
        .padding(EdgeInsets(top: -80, leading: -80, bottom: 0, trailing: -80))
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

private struct FirstRunLandingDrawing: View {
    let width: CGFloat
    let age: Double
    let goalZone: Bool
    let frame: FirstRunLandingFrame
    private var color: Color { goalZone ? RunStyle.goal : RunStyle.orange }
    private var colors: [Color] {
        goalZone ? [RunStyle.goal, .white] : [RunStyle.orange, RunStyle.goal, .white, RunStyle.warmUp]
    }
    var body: some View {
        ZStack {
            Circle().fill(RadialGradient(colors: [color.opacity(0.38), color.opacity(0.10), .clear],
                                         center: .center, startRadius: 0, endRadius: width * 0.48))
                .frame(width: width, height: width).opacity(frame.glow)
                .position(x: width / 2, y: width * 0.43)
            burst
        }
    }
    private var burst: some View {
        let origin = GaugeGeometry.point(age: age, width: width)
        let outward = GaugeGeometry.angle(age) * .pi / 180
        return ZStack {
            ForEach(0..<12, id: \.self) { index in
                let angle = outward + (Double(index) / 11 - 0.5) * .pi * 0.95
                let distance = Double(46 + (index * 11) % 29) * frame.travel
                Circle().fill(colors[index % colors.count])
                    .frame(width: index.isMultiple(of: 2) ? 4 : 5, height: index.isMultiple(of: 2) ? 4 : 5)
                    .opacity(frame.particleOpacity)
                    .position(x: origin.x + cos(angle) * distance, y: origin.y + sin(angle) * distance)
            }
            Circle().stroke(color, lineWidth: 1.5)
                .frame(width: 20 + 108 * frame.ring, height: 20 + 108 * frame.ring)
                .opacity(frame.ringOpacity).position(origin)
        }
    }
}
