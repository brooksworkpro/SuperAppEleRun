import SwiftUI

/// Small, flat details follow the illustration's moving points.
enum RunnerEquipment {
    static func shoe(_ context: inout GraphicsContext, at ankle: CGPoint, angle: Double, item: RunnerReward) {
        var local = context
        local.translateBy(x: ankle.x, y: ankle.y)
        local.rotate(by: .radians(angle))
        var shape = Path()
        shape.move(to: CGPoint(x: -10, y: -8))
        shape.addQuadCurve(to: CGPoint(x: 5, y: -6), control: CGPoint(x: -2, y: -3))
        shape.addQuadCurve(to: CGPoint(x: 22, y: 4), control: CGPoint(x: 21, y: -3))
        shape.addQuadCurve(to: CGPoint(x: 17, y: 12), control: CGPoint(x: 25, y: 12))
        shape.addLine(to: CGPoint(x: -8, y: 12))
        shape.addQuadCurve(to: CGPoint(x: -13, y: 5), control: CGPoint(x: -14, y: 11))
        shape.closeSubpath()
        let upper = item.palette == "Graphite" ? Color(white: 0.76) : item.palette == "Champagne" ? Color(red: 0.91, green: 0.87, blue: 0.76) : item.color
        local.fill(shape, with: .color(upper))
        RunnerGeometry.line(&local, from: CGPoint(x: -6, y: 8), to: CGPoint(x: 16, y: 8), width: 2.5, color: .black.opacity(0.28))
        if item.design > 0 {
            RunnerGeometry.line(&local, from: CGPoint(x: 2, y: -1), to: CGPoint(x: 7, y: 1), width: 2, color: .white.opacity(0.7))
        }
    }

    static func headwear(_ context: inout GraphicsContext, item: RunnerReward) {
        guard item.design != 0 else { return }
        let color = item.id == "headwear-band" ? Color(red: 0.91, green: 0.89, blue: 0.82) : item.color
        if item.design == 3 || item.design == 4 {
            var cap = Path()
            cap.move(to: CGPoint(x: 112, y: 59))
            cap.addQuadCurve(to: CGPoint(x: 155, y: 57), control: CGPoint(x: 130, y: 25))
            cap.closeSubpath()
            context.fill(cap, with: .color(color))
        }
        RunnerGeometry.line(&context, from: CGPoint(x: 113, y: 59), to: CGPoint(x: 154, y: 54), width: 6, color: color)
        if item.design == 2 || item.design == 3 {
            RunnerGeometry.line(&context, from: CGPoint(x: 144, y: 55), to: CGPoint(x: 166, y: 58), width: 4, color: color)
        }
    }

    static func eyewear(_ context: inout GraphicsContext, item: RunnerReward) {
        guard item.design != 0 else { return }
        RunnerGeometry.line(&context, from: CGPoint(x: 135, y: 66), to: CGPoint(x: 155, y: 65), width: 3, color: item.color)
        context.fill(Path(roundedRect: CGRect(x: 142, y: 64, width: 14, height: 8), cornerRadius: 3), with: .color(item.color))
        RunnerGeometry.line(&context, from: CGPoint(x: 146, y: 65), to: CGPoint(x: 152, y: 65), width: 1, color: .white.opacity(0.5))
    }

    static func watch(_ context: inout GraphicsContext, at wrist: CGPoint, angle: Double, item: RunnerReward) {
        guard item.design != 0 else { return }
        var local = context
        local.translateBy(x: wrist.x - 4 * sin(angle), y: wrist.y - 4 * cos(angle))
        local.rotate(by: .radians(-angle))
        local.fill(Path(roundedRect: CGRect(x: -10, y: -5, width: 20, height: 6), cornerRadius: 2), with: .color(item.color))
        local.fill(Path(roundedRect: CGRect(x: -4, y: -7, width: 8, height: 9), cornerRadius: 2), with: .color(Color(white: 0.18)))
    }

    static func trace(_ context: inout GraphicsContext, item: RunnerReward, phase: Double) {
        guard item.design != 0 else { return }
        for index in 0..<2 {
            let y = 157.0 + Double(index) * 12
            var path = Path()
            path.move(to: CGPoint(x: 26, y: y))
            path.addQuadCurve(to: CGPoint(x: 80, y: y - 3), control: CGPoint(x: 56, y: y + sin(phase) * 3))
            context.stroke(path, with: .linearGradient(Gradient(colors: [.clear, item.color.opacity(0.55)]), startPoint: CGPoint(x: 26, y: y), endPoint: CGPoint(x: 80, y: y)), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
        }
    }
}
