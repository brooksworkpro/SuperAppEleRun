import SwiftUI

/// Owner-approved side-profile figure; all geometry uses the 200 × 220 design box.
struct RunnerAvatar: View {
    let vault: RunnerVault
    let phase: Double
    let animated: Bool
    let glow: Color
    var pose: String? = nil
    var bodyChoice: RunnerBody = .male
    var accent: Color? = nil
    /// How far a run has eased into the still pose (0 while running, 1 when settled).
    var ending: Double = 0
    /// Reduce Motion: the starter trail's lines show as a still frame, like other trails.
    var stillLines = false
    private var female: Bool { bodyChoice == .female }

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width / 200, size.height / 220)
            context.translateBy(x: (size.width - 200 * scale) / 2, y: (size.height - 220 * scale) / 2)
            context.scaleBy(x: scale, y: scale)
            // One pose per frame, shared by every part.
            draw(in: &context, motion: RunnerMotion.frame(phase, pose: pose ?? vault.currentPose))
        }.accessibilityHidden(true)
    }

    private func draw(in ctx: inout GraphicsContext, motion: RunnerMotion) {
        platform(&ctx, shadow: motion.shadow)
        ctx.translateBy(x: 0, y: motion.bob)
        var trails = ctx
        trails.translateBy(x: 6, y: -2) // Original effects' hip (94,120) → (100,118).
        let effect = vault.selection(.effect), trailColor = vault.color(.effect)
        if animated {
            // At the end of a run the moving trail fades into the still one.
            var moving = trails
            moving.opacity = 1 - ending
            RunnerTrails.draw(&moving, size: 200, item: effect, color: trailColor, phase: phase * RunnerMotion.duration(pose ?? vault.currentPose))
            if ending > 0 {
                var still = trails
                still.opacity = ending
                RunnerTrails.draw(&still, size: 200, item: effect, color: trailColor, phase: 0)
            }
        } else { RunnerTrails.draw(&trails, size: 200, item: effect, color: trailColor, phase: 0) }
        speedLines(&ctx)
        var upper = ctx
        upper.translateBy(x: 100, y: 118); upper.rotate(by: .degrees(motion.lean)); upper.translateBy(x: -100, y: -118)
        arm(&upper, motion.farArm, far: true)
        leg(&ctx, motion.farLeg, far: true)
        torso(&upper)
        let finish = vault.colorHex(.finish)
        stroke(&upper, path: line(CGPoint(x: 108, y: female ? 71 : 70), CGPoint(x: 110, y: female ? 58.5 : 58)),
               width: female ? 8 : 9, hex: finish)
        var head = upper
        if RunnerFigureDetails.isDark(finish) { head.addFilter(.shadow(color: .white.opacity(0.24), radius: 0.6)) }
        RunnerFigureDetails.head(&head, female: female, ponytail: motion.ponytail,
                                 color: Color(hex: Contrast.mix(finish, toward: 0xFFFFFF, amount: 0.08)), accent: accent)
        RunnerEquipment.headwear(&upper, head: CGPoint(x: 111, y: 46), radius: female ? 13.5 : 14,
                                 item: vault.selection(.headwear), color: vault.color(.headwear))
        RunnerEquipment.face(&upper, head: CGPoint(x: 111, y: 46), radius: female ? 13.5 : 14,
                             item: vault.selection(.eyewear), color: vault.color(.eyewear), ink: .white.opacity(0.65))
        leg(&ctx, motion.nearLeg, far: false)
        arm(&upper, motion.nearArm, far: false)
    }

    private func torso(_ ctx: inout GraphicsContext) {
        var shape = Path(); shape.move(to: CGPoint(x: 100, y: 116))
        if female {
            shape.addCurve(to: CGPoint(x: 106, y: 77), control1: CGPoint(x: 100, y: 101), control2: CGPoint(x: 103, y: 88))
        } else { shape.addLine(to: CGPoint(x: 106, y: 76)) }
        stroke(&ctx, path: shape, width: female ? 23 : 27,
               hex: Contrast.mix(vault.colorHex(.finish), toward: 0, amount: 0.12))
        var stripe = Path(); stripe.move(to: CGPoint(x: female ? 99 : 98.5, y: 113))
        if female {
            stripe.addCurve(to: CGPoint(x: 103.5, y: 81), control1: CGPoint(x: 99, y: 100), control2: CGPoint(x: 101, y: 90))
        } else { stripe.addLine(to: CGPoint(x: 103.5, y: 80)) }
        ctx.stroke(stripe, with: .color(accent ?? RunStyle.orange), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
    }

    private func leg(_ ctx: inout GraphicsContext, _ limb: RunnerMotion.Limb, far: Bool) {
        let hip = CGPoint(x: 100, y: 118)
        let knee = point(hip, limb.upper, 41)
        let shinAngle = limb.upper + limb.lower
        let ankle = point(knee, shinAngle, 37)
        let hex = finish(far)
        stroke(&ctx, path: line(hip, knee), width: female ? 13.5 : 15, hex: hex)
        stroke(&ctx, path: line(knee, ankle), width: female ? 11.5 : 13, hex: hex)
        RunnerFigureDetails.shoe(&ctx, ankle: ankle, angle: shinAngle + limb.foot, female: female,
                                 vault: vault, far: far, accent: accent)
    }

    private func arm(_ ctx: inout GraphicsContext, _ limb: RunnerMotion.Limb, far: Bool) {
        let shoulder = CGPoint(x: 106, y: female ? 75 : 74)
        let elbow = point(shoulder, limb.upper, female ? 26 : 27)
        let angle = limb.upper + limb.lower
        let wrist = point(elbow, angle, female ? 22 : 23)
        let width = female ? 9.5 : 11.0
        stroke(&ctx, path: line(shoulder, elbow), width: female ? 10.5 : 12, hex: finish(far))
        stroke(&ctx, path: line(elbow, wrist), width: width, hex: finish(far))
        if vault.selection(.headwear).design == 1 {
            let hex = vault.colorHex(.headwear)
            let band = line(point(elbow, angle, female ? 12 : 13), point(elbow, angle, female ? 17 : 18))
            ctx.stroke(band, with: .color(Color(hex: far ? Contrast.mix(hex, toward: 0, amount: 0.3) : hex)),
                       style: StrokeStyle(lineWidth: width + 1, lineCap: .butt))
            if vault.selection(.accessory).design == 1 {
                let center = point(elbow, angle, female ? 14.5 : 15.5)
                ctx.fill(Path(roundedRect: CGRect(x: center.x-2, y: center.y-2, width: 4, height: 4), cornerRadius: 1), with: .color(Color(hex: 0x414148)))
            }
        }
    }

    private func platform(_ ctx: inout GraphicsContext, shadow: Double) {
        var ellipse = ctx
        ellipse.translateBy(x: 100, y: 207); ellipse.scaleBy(x: 1, y: 12.0 / 80)
        ellipse.fill(Path(ellipseIn: CGRect(x: -80, y: -80, width: 160, height: 160)),
                     with: .radialGradient(Gradient(colors: [glow.opacity(0.5), .clear]), center: .zero, startRadius: 0, endRadius: 80))
        let radius = (female ? 42.0 : 44) * shadow
        ctx.fill(Path(ellipseIn: CGRect(x: 100-radius, y: 201, width: radius*2, height: 12)), with: .color(.black.opacity(0.55)))
    }

    private func speedLines(_ ctx: inout GraphicsContext) {
        guard animated || stillLines, vault.selection(.effect).design == 0,
              !["victory", "wave"].contains(pose ?? vault.currentPose) else { return }
        // The still frame is where the moving lines are brightest.
        let p = animated ? phase - floor(phase) : 0.3
        let fade = animated ? (p < 0.3 ? p / 0.3 : (1 - p) / 0.7) * (1 - ending) : 1
        let x = 8 - 22 * p
        // The starter trail is these lines: they take the Trail color once one is picked.
        let color = vault.chosenColorHex(.effect).map { Color(hex: $0) } ?? accent ?? RunStyle.accentText
        for (start, end, y) in [(30.0,50.0,96.0),(22,46,110),(32,46,124)] {
            ctx.stroke(line(CGPoint(x: start+x, y: y), CGPoint(x: end+x, y: y)), with: .color(color.opacity(0.4 * fade)),
                       style: StrokeStyle(lineWidth: 3, lineCap: .round))
        }
    }
    private func finish(_ far: Bool) -> UInt32 {
        let hex = vault.colorHex(.finish)
        return far ? Contrast.mix(hex, toward: 0, amount: 0.35) : hex
    }
    private func point(_ p: CGPoint, _ angle: Double, _ length: Double) -> CGPoint {
        let a = angle * .pi / 180
        return CGPoint(x: p.x - sin(a) * length, y: p.y + cos(a) * length)
    }
    private func line(_ a: CGPoint, _ b: CGPoint) -> Path { Path { $0.move(to: a); $0.addLine(to: b) } }
    private func stroke(_ ctx: inout GraphicsContext, path: Path, width: Double, hex: UInt32) {
        let style = StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)
        if RunnerFigureDetails.isDark(hex) {
            ctx.stroke(path, with: .color(.white.opacity(0.24)), style: StrokeStyle(lineWidth: width + 1.1, lineCap: .round))
        }
        ctx.stroke(path, with: .color(Color(hex: hex)), style: style)
    }
}
