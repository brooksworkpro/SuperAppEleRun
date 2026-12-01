import SwiftUI

/// Adapted from the original Rork RunnerFigure: continuous, rounded 2D forms.
struct RunnerAvatar: View {
    let vault: RunnerVault
    let phase: Double
    let animated: Bool
    let glow: Color
    var pose: String? = nil

    @Environment(\.colorScheme) private var scheme
    private var bodyColor: Color { vault.color(.finish) }

    var body: some View {
        Canvas { context, size in
            let s = min(size.width, size.height)
            context.translateBy(x: (size.width - s) / 2, y: (size.height - s) / 2)
            draw(in: &context, size: s)
        }.accessibilityHidden(true)
    }

    private struct Angles {
        var nearArm: (Double, Double)
        var farArm: (Double, Double)
        var nearLeg: (Double, Double)
        var farLeg: (Double, Double)
        var lean: Double
        var bob: Double
    }

    private var angles: Angles {
        let cycle = animated ? sin(phase * 5.2) : 1
        switch pose ?? vault.currentPose {
        case "victory":
            let wave = animated ? sin(phase * 3) * 6 : 0
            return Angles(nearArm: (155 + wave, 15), farArm: (-155 - wave, -15), nearLeg: (8, -4), farLeg: (-6, -4), lean: 0, bob: 0)
        case "wave":
            let wave = animated ? sin(phase * 8) * 25 : 0
            return Angles(nearArm: (150, 35 + wave), farArm: (-12, 25), nearLeg: (8, -4), farLeg: (-6, -4), lean: 2, bob: 0)
        default:
            let id = pose ?? vault.currentPose
            let amp = id == "sprint" ? 1.2 : id == "jog" ? 0.6 : 1
            let lean: Double = id == "sprint" ? 16 : id == "jog" ? 6 : 10
            return Angles(nearArm: (-50 * cycle * amp, 88), farArm: (50 * cycle * amp, 92),
                          nearLeg: (12 + 48 * cycle * amp, -72 - 12 * max(0, -cycle)),
                          farLeg: (12 - 48 * cycle * amp, -72 - 12 * max(0, cycle)),
                          lean: lean, bob: animated ? abs(cycle) * 0.02 : 0)
        }
    }

    private func point(_ from: CGPoint, _ angle: Double, _ length: CGFloat) -> CGPoint {
        let a = angle * .pi / 180
        return CGPoint(x: from.x + sin(a) * length, y: from.y + cos(a) * length)
    }

    private func limb(_ start: CGPoint, _ angles: (Double, Double), length: CGFloat) -> (Path, CGPoint, CGPoint, Double) {
        let mid = point(start, angles.0, length)
        let endAngle = angles.0 + angles.1
        let end = point(mid, endAngle, length * 0.95)
        var path = Path()
        path.move(to: start); path.addLine(to: mid); path.addLine(to: end)
        return (path, mid, end, endAngle)
    }

    private func draw(in ctx: inout GraphicsContext, size s: CGFloat) {
        pedestal(&ctx, size: s)
        RunnerTrails.draw(&ctx, size: s, item: vault.selection(.effect), color: vault.color(.effect), phase: animated ? phase : 0)
        ctx.drawLayer { figure in
            // A neutral edge separates even Onyx/custom black from a dark canvas.
            figure.addFilter(.shadow(color: scheme == .dark ? .white.opacity(0.65) : .black.opacity(0.3), radius: s * 0.005))
            drawFigure(in: &figure, size: s)
        }
    }

    private func drawFigure(in ctx: inout GraphicsContext, size s: CGFloat) {
        let a = angles
        let width = s * 0.1
        let length = s * 0.135
        let hip = CGPoint(x: s * 0.47, y: s * (0.6 - a.bob))
        let neck = point(hip, 180 - a.lean, s * 0.2)
        let shoulder = point(neck, -a.lean, s * 0.03)
        let head = point(neck, 180 - a.lean, s * 0.12)
        let stroke = StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)
        let shade = Color.black.opacity(0.22)
        let farLeg = limb(hip, a.farLeg, length: length)
        ctx.stroke(farLeg.0, with: .color(bodyColor), style: stroke)
        ctx.stroke(farLeg.0, with: .color(shade), style: stroke)
        shoe(&ctx, at: farLeg.2, angle: farLeg.3, size: s, shaded: true)
        let farArm = limb(shoulder, a.farArm, length: length)
        let armStroke = StrokeStyle(lineWidth: width * 0.9, lineCap: .round, lineJoin: .round)
        ctx.stroke(farArm.0, with: .color(bodyColor), style: armStroke)
        ctx.stroke(farArm.0, with: .color(shade), style: armStroke)
        wristband(&ctx, from: farArm.1, to: farArm.2, width: width, shaded: true)
        var torso = Path(); torso.move(to: hip); torso.addLine(to: neck)
        ctx.stroke(torso, with: .linearGradient(Gradient(colors: [bodyColor, bodyColor.opacity(0.85)]), startPoint: neck, endPoint: hip),
                   style: StrokeStyle(lineWidth: s * 0.17, lineCap: .round))
        heartbeat(&ctx, hip: hip, neck: neck, size: s)
        let nearLeg = limb(hip, a.nearLeg, length: length)
        ctx.stroke(nearLeg.0, with: .color(bodyColor), style: stroke)
        shoe(&ctx, at: nearLeg.2, angle: nearLeg.3, size: s, shaded: false)
        let r = s * 0.095
        ctx.fill(Path(ellipseIn: CGRect(x: head.x - r, y: head.y - r, width: r * 2, height: r * 2)), with: .color(bodyColor))
        let hex = vault.colorHex(.finish)
        let luminance = Double((hex >> 16) & 255) * 0.21 + Double((hex >> 8) & 255) * 0.72 + Double(hex & 255) * 0.07
        let ink: Color = luminance < 80 ? .white.opacity(0.85) : .black.opacity(0.75)
        RunnerEquipment.face(&ctx, head: head, radius: r, item: vault.selection(.eyewear), color: vault.color(.eyewear), ink: ink)
        RunnerEquipment.headwear(&ctx, head: head, radius: r, item: vault.selection(.headwear), color: vault.color(.headwear))
        let nearArm = limb(shoulder, a.nearArm, length: length)
        ctx.stroke(nearArm.0, with: .color(bodyColor), style: armStroke)
        wristband(&ctx, from: nearArm.1, to: nearArm.2, width: width, shaded: false)
    }

    private func shoe(_ ctx: inout GraphicsContext, at foot: CGPoint, angle: Double, size s: CGFloat, shaded: Bool) {
        let r = angle * .pi / 180
        let forward = CGPoint(x: cos(r), y: -sin(r))
        var path = Path()
        path.move(to: CGPoint(x: foot.x - forward.x * s * 0.015, y: foot.y - forward.y * s * 0.015))
        path.addLine(to: CGPoint(x: foot.x + forward.x * s * 0.07, y: foot.y + forward.y * s * 0.07))
        let item = vault.selection(.shoes)
        let color = vault.color(.shoes)
        let width = s * (item.design == 3 ? 0.078 : item.design == 4 ? 0.11 : 0.095)
        let stroke = StrokeStyle(lineWidth: width, lineCap: .round)
        ctx.stroke(path, with: .color(.gray.opacity(0.7)), style: StrokeStyle(lineWidth: width + s * 0.009, lineCap: .round))
        ctx.stroke(path, with: .color(color), style: stroke)
        if item.design == 4 {
            RunnerGeometry.line(&ctx, from: foot, to: CGPoint(x: foot.x, y: foot.y - s * 0.055), width: s * 0.065, color: color)
        }
        if shaded { ctx.stroke(path, with: .color(.black.opacity(0.15)), style: stroke) }
        let start = CGPoint(x: foot.x + forward.x * s * 0.005 + forward.y * s * 0.03, y: foot.y + forward.y * s * 0.005 - forward.x * s * 0.03 + s * 0.032)
        let end = CGPoint(x: foot.x + forward.x * s * 0.06 + forward.y * s * 0.03, y: foot.y + forward.y * s * 0.06 - forward.x * s * 0.03 + s * 0.032)
        RunnerGeometry.line(&ctx, from: start, to: end, width: s * 0.012, color: .black.opacity(0.25))
        if item.design == 2 {
            for i in 0..<3 {
                let x = start.x + (end.x - start.x) * CGFloat(i) / 3
                let y = start.y + (end.y - start.y) * CGFloat(i) / 3
                RunnerGeometry.line(&ctx, from: CGPoint(x: x, y: y), to: CGPoint(x: x, y: y + s * 0.015), width: s * 0.009, color: color)
            }
        }
        if item.design == 3 {
            RunnerGeometry.line(&ctx, from: foot, to: CGPoint(x: foot.x + forward.x * s * 0.045, y: foot.y + forward.y * s * 0.045), width: s * 0.009, color: .white.opacity(0.6))
        }
    }

    private func wristband(_ ctx: inout GraphicsContext, from mid: CGPoint, to end: CGPoint, width: CGFloat, shaded: Bool) {
        let band = vault.selection(.headwear)
        guard band.design == 1 else { return }
        let color = vault.color(.headwear)
        let start = CGPoint(x: mid.x + (end.x - mid.x) * 0.62, y: mid.y + (end.y - mid.y) * 0.62)
        let finish = CGPoint(x: mid.x + (end.x - mid.x) * 0.8, y: mid.y + (end.y - mid.y) * 0.8)
        var p = Path(); p.move(to: start); p.addLine(to: finish)
        let stroke = StrokeStyle(lineWidth: width * 1.12, lineCap: .butt)
        ctx.stroke(p, with: .color(color), style: stroke)
        if shaded { ctx.stroke(p, with: .color(.black.opacity(0.22)), style: stroke) }
        if vault.selection(.accessory).design == 1 {
            let center = CGPoint(x: (start.x + finish.x) / 2, y: (start.y + finish.y) / 2)
            ctx.fill(Path(roundedRect: CGRect(x: center.x - width * 0.3, y: center.y - width * 0.25, width: width * 0.6, height: width * 0.5), cornerRadius: width * 0.12), with: .color(Color(hex: 0x414148)))
        }
    }

    private func heartbeat(_ ctx: inout GraphicsContext, hip: CGPoint, neck: CGPoint, size s: CGFloat) {
        let chest = CGPoint(x: (hip.x + neck.x) / 2 + s * 0.01, y: (hip.y + neck.y) / 2 - s * 0.02)
        let w = s * 0.035
        let points: [(CGFloat, CGFloat)] = [(-1.3, 0), (-0.5, 0), (-0.2, -0.9), (0.2, 0.8), (0.5, 0), (1.3, 0)]
        var path = Path()
        path.addLines(points.map { CGPoint(x: chest.x + $0.0 * w, y: chest.y + $0.1 * w) })
        ctx.stroke(path, with: .color(.white), style: StrokeStyle(lineWidth: s * 0.011, lineCap: .round, lineJoin: .round))
    }

    private func pedestal(_ ctx: inout GraphicsContext, size s: CGFloat) {
        let rect = CGRect(x: s * 0.2, y: s * 0.87, width: s * 0.6, height: s * 0.1)
        ctx.drawLayer { layer in
            layer.addFilter(.blur(radius: s * 0.045))
            layer.fill(Path(ellipseIn: rect.insetBy(dx: -s * 0.08, dy: -s * 0.01)), with: .color(glow.opacity(0.22)))
        }
        let ellipse = Path(ellipseIn: rect)
        ctx.fill(ellipse, with: .linearGradient(Gradient(colors: [glow.opacity(0.8), glow.opacity(0.48)]), startPoint: rect.origin, endPoint: CGPoint(x: rect.midX, y: rect.maxY)))
        ctx.stroke(ellipse, with: .color(.white.opacity(0.28)), lineWidth: 1)
    }

}
