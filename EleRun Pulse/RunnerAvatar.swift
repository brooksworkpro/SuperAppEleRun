import SwiftUI

/// A flat, soft-edged athletic illustration, guided by the original runner reference.
struct RunnerAvatar: View {
    let vault: RunnerVault
    let phase: Double
    let dark: Bool

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width / 240, size.height / 300)
            context.translateBy(x: (size.width - 240 * scale) / 2, y: (size.height - 300 * scale) / 2)
            context.scaleBy(x: scale, y: scale)
            draw(in: &context)
        }
        .accessibilityHidden(true)
    }

    private func draw(in context: inout GraphicsContext) {
        let finish = vault.selection(.finish)
        let bodyColor = finish.palette == "Stone" ? Color(white: dark ? 0.57 : 0.43) : finish.color
        let farColor = bodyColor.opacity(0.7)
        context.fill(Path(ellipseIn: CGRect(x: 78, y: 279, width: 86, height: 5)), with: .color(.primary.opacity(0.07)))
        RunnerEquipment.trace(&context, item: vault.selection(.effect), phase: phase)
        context.translateBy(x: 0, y: -2.5 * cos(phase * 2))
        leg(&context, phase: phase + .pi, color: farColor)
        arm(&context, phase: phase + .pi, color: farColor, watch: false)
        torso(&context, color: bodyColor)
        leg(&context, phase: phase, color: bodyColor)
        arm(&context, phase: phase, color: bodyColor, watch: true)
        head(&context, color: bodyColor)
    }

    private func torso(_ context: inout GraphicsContext, color: Color) {
        var body = Path()
        body.move(to: CGPoint(x: 123, y: 92))
        body.addCurve(to: CGPoint(x: 144, y: 117), control1: CGPoint(x: 139, y: 90), control2: CGPoint(x: 146, y: 101))
        body.addCurve(to: CGPoint(x: 126, y: 173), control1: CGPoint(x: 140, y: 137), control2: CGPoint(x: 130, y: 157))
        body.addQuadCurve(to: CGPoint(x: 96, y: 166), control: CGPoint(x: 112, y: 184))
        body.addCurve(to: CGPoint(x: 105, y: 112), control1: CGPoint(x: 91, y: 150), control2: CGPoint(x: 101, y: 124))
        body.addQuadCurve(to: CGPoint(x: 123, y: 92), control: CGPoint(x: 108, y: 96))
        context.fill(body, with: .color(color))
        let suit = vault.selection(.suit)
        if !suit.starter {
            RunnerGeometry.line(&context, from: CGPoint(x: 130, y: 113), to: CGPoint(x: 126, y: 141), width: 3, color: suit.color)
        }
    }

    private func leg(_ context: inout GraphicsContext, phase: Double, color: Color) {
        let hip = CGPoint(x: 111, y: 165)
        let angle = 0.78 * sin(phase)
        let knee = RunnerGeometry.point(from: hip, length: 48, angle: angle)
        let bend = 0.25 + 1.5 * max(0, -cos(phase))
        let ankle = RunnerGeometry.point(from: knee, length: 47, angle: angle - bend)
        RunnerGeometry.limb(&context, from: hip, via: knee, to: ankle, width: 21, color: color)
        RunnerEquipment.shoe(&context, at: ankle, angle: -0.16 + 0.35 * cos(phase), item: vault.selection(.shoes))
    }

    private func arm(_ context: inout GraphicsContext, phase: Double, color: Color, watch: Bool) {
        let shoulder = CGPoint(x: 123, y: 108)
        let angle = -0.22 - 0.7 * sin(phase)
        let elbow = RunnerGeometry.point(from: shoulder, length: 39, angle: angle)
        let wrist = RunnerGeometry.point(from: elbow, length: 34, angle: angle + 1.55)
        RunnerGeometry.limb(&context, from: shoulder, via: elbow, to: wrist, width: 17, color: color)
        if watch { RunnerEquipment.watch(&context, at: wrist, angle: angle + 1.55, item: vault.selection(.accessory)) }
    }

    private func head(_ context: inout GraphicsContext, color: Color) {
        RunnerGeometry.line(&context, from: CGPoint(x: 126, y: 100), to: CGPoint(x: 132, y: 83), width: 16, color: color)
        context.fill(Path(ellipseIn: CGRect(x: 112, y: 43, width: 44, height: 47)), with: .color(color))
        RunnerEquipment.headwear(&context, item: vault.selection(.headwear))
        RunnerEquipment.eyewear(&context, item: vault.selection(.eyewear))
    }
}
