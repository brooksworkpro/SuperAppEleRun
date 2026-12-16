import SwiftUI

private struct ClimbLandingFrame: Sendable {
    var glow = 0.0
    var travel = 0.0
    var particleOpacity = 0.0
    var ring = 0.0
    var ringOpacity = 0.0
}

/// The end of setup: as the number lands, a ring and a few particles leave the summit.
struct ClimbLanding: View {
    let goalZone: Bool
    let landed: Bool
    var body: some View {
        Color.clear.keyframeAnimator(initialValue: ClimbLandingFrame(), trigger: landed) { _, frame in
            ClimbLandingDrawing(goalZone: goalZone, frame: frame)
        } keyframes: { _ in
            KeyframeTrack(\.glow) {
                CubicKeyframe(1, duration: 0.12)
                CubicKeyframe(0, duration: 0.88)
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
        }.frame(width: 360, height: 360)
    }
}

private struct ClimbLandingDrawing: View {
    let goalZone: Bool
    let frame: ClimbLandingFrame
    private var color: Color { goalZone ? RunStyle.goal : RunStyle.orange }
    private var colors: [Color] {
        goalZone ? [RunStyle.goal, .white] : [RunStyle.orange, RunStyle.goal, .white, RunStyle.warmUp]
    }
    var body: some View {
        ZStack {
            Circle().fill(RadialGradient(colors: [color.opacity(0.38), color.opacity(0.10), .clear],
                                         center: .center, startRadius: 0, endRadius: 170))
                .opacity(frame.glow)
            ForEach(0..<12, id: \.self) { index in
                let angle = -Double.pi / 2 + (Double(index) / 11 - 0.5) * .pi * 0.95
                let distance = Double(46 + (index * 11) % 29) * frame.travel
                Circle().fill(colors[index % colors.count])
                    .frame(width: index.isMultiple(of: 2) ? 4 : 5, height: index.isMultiple(of: 2) ? 4 : 5)
                    .opacity(frame.particleOpacity)
                    .offset(x: cos(angle) * distance, y: sin(angle) * distance)
            }
            Circle().stroke(color, lineWidth: 1.5)
                .frame(width: 20 + 108 * frame.ring, height: 20 + 108 * frame.ring)
                .opacity(frame.ringOpacity)
        }
    }
}
