import SwiftUI

/// Side-profile points keep limbs continuous, with no visible joints or rig.
enum RunnerGeometry {
    static func point(from start: CGPoint, length: Double, angle: Double) -> CGPoint {
        CGPoint(x: start.x + sin(angle) * length, y: start.y + cos(angle) * length)
    }

    static func limb(_ context: inout GraphicsContext, from start: CGPoint, via bend: CGPoint,
                     to end: CGPoint, width: CGFloat, color: Color) {
        let before = CGPoint(x: start.x * 0.12 + bend.x * 0.88, y: start.y * 0.12 + bend.y * 0.88)
        let after = CGPoint(x: end.x * 0.12 + bend.x * 0.88, y: end.y * 0.12 + bend.y * 0.88)
        var path = Path()
        path.move(to: start)
        path.addLine(to: before)
        path.addQuadCurve(to: after, control: bend)
        path.addLine(to: end)
        context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
    }

    static func line(_ context: inout GraphicsContext, from: CGPoint, to: CGPoint, width: CGFloat, color: Color) {
        var path = Path()
        path.move(to: from)
        path.addLine(to: to)
        context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
    }
}
