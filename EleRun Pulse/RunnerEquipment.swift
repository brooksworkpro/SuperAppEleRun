import SwiftUI

/// The original runner's small, flat face and accessories. No 3D materials or rig.
enum RunnerEquipment {
    static func face(_ ctx: inout GraphicsContext, head: CGPoint, radius r: CGFloat, item: RunnerReward) {
        let ink = Color(hex: 0x2A1206).opacity(0.85)
        let eyeY = head.y - r * 0.05
        if item.design == 0 {
            for dx in [0.15, 0.6] as [CGFloat] {
                var eye = Path()
                eye.addArc(center: CGPoint(x: head.x + r * dx, y: eyeY + r * 0.08), radius: r * 0.13,
                           startAngle: .degrees(200), endAngle: .degrees(340), clockwise: false)
                ctx.stroke(eye, with: .color(ink), style: StrokeStyle(lineWidth: r * 0.1, lineCap: .round))
            }
        } else {
            let color = item.id == "eyewear-silver" ? Color(hex: 0xDADBDD) : item.color
            for dx in [0.15, 0.62] as [CGFloat] {
                let rect = CGRect(x: head.x + r * dx - r * 0.2, y: eyeY - r * 0.12, width: r * 0.4, height: r * 0.28)
                ctx.fill(Path(roundedRect: rect, cornerRadius: r * 0.1), with: .color(color))
                ctx.fill(Path(roundedRect: rect.insetBy(dx: r * 0.06, dy: r * 0.06), cornerRadius: r * 0.05), with: .color(.white.opacity(0.25)))
            }
            line(&ctx, CGPoint(x: head.x + r * 0.35, y: eyeY), CGPoint(x: head.x + r * 0.42, y: eyeY), r * 0.07, color)
            line(&ctx, CGPoint(x: head.x - r * 0.05, y: eyeY), CGPoint(x: head.x - r * 0.6, y: eyeY - r * 0.05), r * 0.07, color)
        }
        var smile = Path()
        smile.addArc(center: CGPoint(x: head.x + r * 0.42, y: head.y + r * 0.22), radius: r * 0.24,
                     startAngle: .degrees(20), endAngle: .degrees(150), clockwise: false)
        ctx.stroke(smile, with: .color(ink), style: StrokeStyle(lineWidth: r * 0.1, lineCap: .round))
    }

    static func headwear(_ ctx: inout GraphicsContext, head: CGPoint, radius r: CGFloat, item: RunnerReward) {
        guard item.design != 0 else { return }
        let band = CGRect(x: head.x - r * 1.02, y: head.y - r * 0.62, width: r * 2.04, height: r * 0.32)
        let color = item.id == "headwear-band" ? Color(hex: 0xF5F5F2) : item.color
        if item.design == 1 || item.design == 2 {
            ctx.fill(Path(roundedRect: band, cornerRadius: r * 0.12), with: .color(color))
            if item.id == "headwear-band" {
                ctx.fill(Path(CGRect(x: band.minX, y: band.midY - r * 0.04, width: band.width, height: r * 0.08)), with: .color(Color(hex: 0xFF5A1F)))
            }
        } else if item.design == 3 || item.design == 4 {
            var dome = Path()
            dome.addArc(center: CGPoint(x: head.x, y: head.y - r * 0.25), radius: r * 1.02,
                        startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
            dome.closeSubpath()
            ctx.fill(dome, with: .color(color))
        } else {
            var crown = Path()
            let y = head.y - r * 0.8
            let x = head.x - r * 0.75
            crown.addLines([CGPoint(x: x, y: y), CGPoint(x: x, y: y - r * 0.55),
                            CGPoint(x: x + r * 0.4, y: y - r * 0.25), CGPoint(x: x + r * 0.75, y: y - r * 0.7),
                            CGPoint(x: x + r * 1.1, y: y - r * 0.25), CGPoint(x: x + r * 1.5, y: y - r * 0.55),
                            CGPoint(x: x + r * 1.5, y: y)])
            crown.closeSubpath()
            ctx.fill(crown, with: .color(color))
        }
        if item.design == 2 || item.design == 3 {
            let brim = CGRect(x: head.x + r * 0.3, y: head.y - r * 0.35, width: r * 1.05, height: r * 0.22)
            ctx.fill(Path(roundedRect: brim, cornerRadius: r * 0.11), with: .color(color))
        }
    }

    private static func line(_ ctx: inout GraphicsContext, _ a: CGPoint, _ b: CGPoint, _ width: CGFloat, _ color: Color) {
        RunnerGeometry.line(&ctx, from: a, to: b, width: width, color: color)
    }
}
