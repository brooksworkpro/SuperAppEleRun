import SwiftUI

/// Flat accessories with identical palette resolution in swatches and on the runner.
enum RunnerEquipment {
    static func face(_ ctx: inout GraphicsContext, head: CGPoint, radius r: CGFloat,
                     item: RunnerReward, color: Color, ink: Color) {
        let eyeY = head.y - r * 0.05
        if item.design == 0 {
            for dx in [0.15, 0.6] as [CGFloat] {
                var eye = Path()
                eye.addArc(center: CGPoint(x: head.x + r * dx, y: eyeY + r * 0.08), radius: r * 0.13,
                           startAngle: .degrees(200), endAngle: .degrees(340), clockwise: false)
                ctx.stroke(eye, with: .color(ink), style: StrokeStyle(lineWidth: r * 0.1, lineCap: .round))
            }
        } else if item.design == 3 {
            let rect = CGRect(x: head.x - r * 0.14, y: eyeY - r * 0.2, width: r * 1.15, height: r * 0.43)
            let shield = Path(roundedRect: rect, cornerRadius: r * 0.13)
            ctx.fill(shield, with: .color(color))
            ctx.stroke(shield, with: .color(ink.opacity(0.6)), lineWidth: r * 0.04)
            line(&ctx, CGPoint(x: rect.minX + r * 0.18, y: rect.minY + r * 0.09),
                 CGPoint(x: rect.maxX - r * 0.2, y: rect.minY + r * 0.09), r * 0.05, .white.opacity(0.55))
        } else {
            for dx in [0.12, 0.65] as [CGFloat] {
                let aviator = item.id == "eyewear-copper"
                let rect = CGRect(x: head.x + r * dx - r * 0.22, y: eyeY - r * 0.17,
                                  width: r * 0.44, height: r * (aviator ? 0.48 : 0.34))
                let lens = item.design == 2 ? Path(ellipseIn: rect) : Path(roundedRect: rect, cornerRadius: r * (aviator ? 0.18 : 0.07))
                ctx.fill(lens, with: .color(color))
                ctx.stroke(lens, with: .color(ink.opacity(0.6)), lineWidth: r * 0.045)
                ctx.fill(Path(ellipseIn: rect.insetBy(dx: r * 0.12, dy: r * 0.1)), with: .color(.white.opacity(0.3)))
            }
            line(&ctx, CGPoint(x: head.x + r * 0.32, y: eyeY), CGPoint(x: head.x + r * 0.44, y: eyeY), r * 0.07, color)
        }
        if item.design != 0 {
            line(&ctx, CGPoint(x: head.x - r * 0.06, y: eyeY), CGPoint(x: head.x - r * 0.63, y: eyeY - r * 0.08), r * 0.08, color)
        }
        var smile = Path()
        smile.addArc(center: CGPoint(x: head.x + r * 0.42, y: head.y + r * 0.22), radius: r * 0.24,
                     startAngle: .degrees(20), endAngle: .degrees(150), clockwise: false)
        ctx.stroke(smile, with: .color(ink), style: StrokeStyle(lineWidth: r * 0.1, lineCap: .round))
    }

    static func headwear(_ ctx: inout GraphicsContext, head: CGPoint, radius r: CGFloat, item: RunnerReward, color: Color) {
        guard item.design != 0 else { return }
        let band = CGRect(x: head.x - r * 1.02, y: head.y - r * 0.62, width: r * 2.04, height: r * 0.32)
        if item.design == 1 {
            ctx.fill(Path(roundedRect: band, cornerRadius: r * 0.12), with: .color(color))
            ctx.stroke(Path(roundedRect: band, cornerRadius: r * 0.12), with: .color(.gray.opacity(0.5)), lineWidth: r * 0.03)
        } else if item.design == 2 || item.design == 3 || item.design == 4 {
            var dome = Path()
            dome.addArc(center: CGPoint(x: head.x, y: head.y - r * 0.35), radius: r * 1.04,
                        startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
            dome.closeSubpath()
            ctx.fill(dome, with: .color(color))
            if item.design == 2 || item.design == 4 {
                let cuff = Path(roundedRect: band, cornerRadius: r * 0.12)
                ctx.fill(cuff, with: .color(color))
                ctx.stroke(cuff, with: .color(.gray.opacity(0.55)), lineWidth: r * 0.045)
                for dx in [-0.7, -0.3, 0.1, 0.5] as [CGFloat] {
                    line(&ctx, CGPoint(x: head.x + dx * r, y: band.minY + r * 0.06),
                         CGPoint(x: head.x + dx * r, y: band.maxY - r * 0.06), r * 0.035, .white.opacity(0.3))
                }
            } else {
                let brim = CGRect(x: head.x + r * 0.3, y: head.y - r * 0.4, width: r * 1.15, height: r * 0.22)
                ctx.fill(Path(roundedRect: brim, cornerRadius: r * 0.11), with: .color(color))
            }
        } else {
            var crown = Path()
            let y = head.y - r * 0.8, x = head.x - r * 0.75
            crown.addLines([CGPoint(x: x, y: y), CGPoint(x: x, y: y - r * 0.55),
                CGPoint(x: x + r * 0.4, y: y - r * 0.25), CGPoint(x: x + r * 0.75, y: y - r * 0.7),
                CGPoint(x: x + r * 1.1, y: y - r * 0.25), CGPoint(x: x + r * 1.5, y: y - r * 0.55), CGPoint(x: x + r * 1.5, y: y)])
            crown.closeSubpath(); ctx.fill(crown, with: .color(color))
        }
    }
    private static func line(_ ctx: inout GraphicsContext, _ a: CGPoint, _ b: CGPoint, _ width: CGFloat, _ color: Color) {
        RunnerGeometry.line(&ctx, from: a, to: b, width: width, color: color)
    }
}
