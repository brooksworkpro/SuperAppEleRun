import SwiftUI

/// Low-density, deterministic effects; the stage owns the motion/lifecycle budget.
enum RunnerTrails {
    static func draw(_ ctx: inout GraphicsContext, size s: CGFloat, item: RunnerReward, color: Color, phase: Double) {
        guard item.design != 0 else { return }
        let t = phase.truncatingRemainder(dividingBy: 120)
        switch item.design {
        case 1: ribbons(&ctx, s, color, t, count: item.id == "effect-moss" ? 3 : 1)
        case 2: particles(&ctx, s, color, t, stars: item.id == "effect-violet", fireflies: false)
        case 3: ribbons(&ctx, s, color, t, count: 4)
        case 4: ripples(&ctx, s, color, t)
        case 5: orbit(&ctx, s, color, t)
        case 6: particles(&ctx, s, color, t, stars: false, fireflies: true)
        case 7: comet(&ctx, s, color, t)
        case 8: petals(&ctx, s, color, t)
        case 9: echoes(&ctx, s, color, t)
        case 10: particles(&ctx, s, color, t, stars: true, fireflies: true)
        case 11: rain(&ctx, s, color, t)
        case 12: ribbons(&ctx, s, color, t, count: 6)
        default: constellation(&ctx, s, color, t)
        }
    }
    private static func ribbons(_ ctx: inout GraphicsContext, _ s: CGFloat, _ color: Color, _ t: Double, count: Int) {
        for i in 0..<count {
            var path = Path()
            let y = s * (0.56 + Double(i) * 0.025)
            path.move(to: CGPoint(x: s * 0.03, y: y))
            path.addCurve(to: CGPoint(x: s * 0.4, y: y),
                control1: CGPoint(x: s * 0.15, y: y + sin(t * 1.5 + Double(i)) * s * 0.04),
                control2: CGPoint(x: s * 0.28, y: y - sin(t * 1.5 + Double(i)) * s * 0.04))
            let gradient = Gradient(colors: [color.opacity(0), color.opacity(count > 3 ? 0.22 : 0.4)])
            ctx.stroke(path, with: .linearGradient(gradient, startPoint: CGPoint(x: 0, y: y), endPoint: CGPoint(x: s * 0.4, y: y)),
                       style: StrokeStyle(lineWidth: s * (count > 3 ? 0.014 : 0.007), lineCap: .round))
        }
    }
    private static func particles(_ ctx: inout GraphicsContext, _ s: CGFloat, _ c: Color, _ t: Double, stars: Bool, fireflies: Bool) {
        for i in 0..<12 {
            let seed = Double(i)
            let travel = (seed / 12 + t * 0.16).truncatingRemainder(dividingBy: 1)
            let x = s * (0.39 - travel * 0.37)
            let y = s * (0.57 + sin(seed * 4.1 + t * 0.9) * (fireflies ? 0.15 : 0.08))
            let r = s * (stars ? 0.008 : 0.005) * (1 - travel * 0.5)
            let opacity = (1 - travel) * (0.3 + 0.3 * abs(sin(seed + t)))
            if stars {
                RunnerGeometry.line(&ctx, from: CGPoint(x: x - r, y: y), to: CGPoint(x: x + r, y: y), width: s * 0.003, color: c.opacity(opacity))
                RunnerGeometry.line(&ctx, from: CGPoint(x: x, y: y - r), to: CGPoint(x: x, y: y + r), width: s * 0.003, color: c.opacity(opacity))
            } else {
                ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r * 2, height: r * 2)), with: .color(c.opacity(opacity)))
            }
        }
    }
    private static func ripples(_ ctx: inout GraphicsContext, _ s: CGFloat, _ c: Color, _ t: Double) {
        for i in 0..<3 {
            let p = (Double(i) / 3 + t * 0.22).truncatingRemainder(dividingBy: 1)
            let rect = CGRect(x: s * (0.48 - p * 0.28), y: s * (0.91 - p * 0.035), width: s * p * 0.56, height: s * p * 0.07)
            ctx.stroke(Path(ellipseIn: rect), with: .color(c.opacity((1 - p) * 0.4)), lineWidth: s * 0.004)
        }
    }
    private static func orbit(_ ctx: inout GraphicsContext, _ s: CGFloat, _ c: Color, _ t: Double) {
        let rect = CGRect(x: s * 0.13, y: s * 0.38, width: s * 0.67, height: s * 0.38)
        ctx.stroke(Path(ellipseIn: rect), with: .color(c.opacity(0.12)), lineWidth: s * 0.003)
        for i in 0..<3 {
            let a = t * 0.8 + Double(i) * 2.1
            let p = CGPoint(x: rect.midX + cos(a) * rect.width / 2, y: rect.midY + sin(a) * rect.height / 2)
            ctx.fill(Path(ellipseIn: CGRect(x: p.x, y: p.y, width: s * 0.014, height: s * 0.014)), with: .color(c.opacity(0.6)))
        }
    }
    private static func comet(_ ctx: inout GraphicsContext, _ s: CGFloat, _ c: Color, _ t: Double) {
        ribbons(&ctx, s, c, t, count: 1)
        let x = s * (0.16 + 0.05 * sin(t))
        ctx.fill(Path(ellipseIn: CGRect(x: x, y: s * 0.56, width: s * 0.025, height: s * 0.025)), with: .color(c.opacity(0.65)))
    }
    private static func petals(_ ctx: inout GraphicsContext, _ s: CGFloat, _ c: Color, _ t: Double) {
        for i in 0..<7 {
            let p = (Double(i) / 7 + t * 0.1).truncatingRemainder(dividingBy: 1)
            var layer = ctx
            layer.translateBy(x: s * (0.4 - p * 0.36), y: s * (0.52 + p * 0.2 + sin(Double(i) + t) * 0.04))
            layer.rotate(by: .radians(t * 0.5 + Double(i)))
            layer.fill(Path(ellipseIn: CGRect(x: 0, y: 0, width: s * 0.012, height: s * 0.026)), with: .color(c.opacity((1 - p) * 0.5)))
        }
    }
    private static func echoes(_ ctx: inout GraphicsContext, _ s: CGFloat, _ c: Color, _ t: Double) {
        for i in 0..<4 {
            let p = (Double(i) / 4 + t * 0.2).truncatingRemainder(dividingBy: 1)
            let x = s * (0.36 - p * 0.3)
            var arc = Path()
            arc.addArc(center: CGPoint(x: x, y: s * 0.59), radius: s * (0.03 + p * 0.12), startAngle: .degrees(120), endAngle: .degrees(240), clockwise: false)
            ctx.stroke(arc, with: .color(c.opacity((1 - p) * 0.35)), lineWidth: s * 0.005)
        }
    }
    private static func rain(_ ctx: inout GraphicsContext, _ s: CGFloat, _ c: Color, _ t: Double) {
        for i in 0..<10 {
            let p = (Double(i) * 0.37 + t * 0.22).truncatingRemainder(dividingBy: 1)
            let x = s * (0.04 + Double(i % 5) * 0.065)
            let y = s * (0.36 + p * 0.4)
            RunnerGeometry.line(&ctx, from: CGPoint(x: x, y: y), to: CGPoint(x: x - s * 0.012, y: y + s * 0.03), width: s * 0.003, color: c.opacity((1 - p) * 0.4))
        }
    }
    private static func constellation(_ ctx: inout GraphicsContext, _ s: CGFloat, _ c: Color, _ t: Double) {
        var last: CGPoint?
        for i in 0..<7 {
            let p = CGPoint(x: s * (0.05 + Double(i) * 0.048), y: s * (0.55 + sin(Double(i) * 2 + t * 0.3) * 0.1))
            if let last { RunnerGeometry.line(&ctx, from: last, to: p, width: s * 0.002, color: c.opacity(0.18)) }
            ctx.fill(Path(ellipseIn: CGRect(x: p.x, y: p.y, width: s * 0.009, height: s * 0.009)), with: .color(c.opacity(0.5)))
            last = p
        }
    }
}
