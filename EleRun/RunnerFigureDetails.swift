import SwiftUI

/// Details in the owner-specified 200 × 220 design coordinates.
@MainActor enum RunnerFigureDetails {
    static func head(_ context: inout GraphicsContext, female: Bool, ponytail: Double, color: Color, accent: Color? = nil) {
        if female {
            var tail = context
            tail.translateBy(x: 99, y: 40); tail.rotate(by: .degrees(ponytail)); tail.translateBy(x: -99, y: -40)
            var path = Path(); path.move(to: CGPoint(x: 99, y: 38))
            path.addCurve(to: CGPoint(x: 81.5, y: 51.5), control1: CGPoint(x: 90, y: 38), control2: CGPoint(x: 83.5, y: 43))
            path.addCurve(to: CGPoint(x: 93.9, y: 49.9), control1: CGPoint(x: 85.5, y: 48.5), control2: CGPoint(x: 90.5, y: 47.9))
            path.addCurve(to: CGPoint(x: 99, y: 38), control1: CGPoint(x: 91.7, y: 45.7), control2: CGPoint(x: 93.9, y: 41.1))
            path.closeSubpath(); tail.fill(path, with: .color(Color(hex: 0x3A3A40)))
        }
        let r = female ? 13.5 : 14.0
        context.fill(Path(ellipseIn: CGRect(x: 111-r, y: 46-r, width: r*2, height: r*2)), with: .color(color))
        var hair = Path(); hair.move(to: CGPoint(x: 97.5, y: 45))
        hair.addArc(center: CGPoint(x: 110.9928067, y: 44.5593557), radius: 13.5,
                    startAngle: .degrees(178.1295151), endAngle: .degrees(328.4719964), clockwise: false)
        hair.addCurve(to: CGPoint(x: 102, y: 40), control1: CGPoint(x: 115.5, y: 34.5), control2: CGPoint(x: 106.5, y: 35))
        hair.closeSubpath(); context.fill(hair, with: .color(Color(hex: 0x3A3A40)))
        if female {
            context.fill(Path(ellipseIn: CGRect(x: 96.4, y: 37.4, width: 5.2, height: 5.2)), with: .color(accent ?? RunStyle.orange))
        }
    }

    static func shoe(_ context: inout GraphicsContext, ankle: CGPoint, angle: Double, female: Bool,
                     vault: RunnerVault, far: Bool, accent: Color? = nil) {
        var ctx = context
        ctx.translateBy(x: ankle.x, y: ankle.y); ctx.rotate(by: .degrees(angle))
        let colorHex = vault.colorHex(.shoes)
        let hex = far ? Contrast.mix(colorHex, toward: 0, amount: 0.30) : colorHex
        let color = Color(hex: hex)
        let item = vault.selection(.shoes)
        var shoe = Path(); shoe.move(to: CGPoint(x: -7, y: female ? -3.5 : -4))
        shoe.addLine(to: CGPoint(x: female ? 7 : 8, y: female ? -3.5 : -4))
        shoe.addCurve(to: CGPoint(x: female ? 15.5 : 17, y: 3),
                      control1: CGPoint(x: female ? 12 : 13, y: female ? -3.5 : -4),
                      control2: CGPoint(x: female ? 15.5 : 17, y: female ? -0.5 : -1))
        shoe.addLine(to: CGPoint(x: female ? 15.5 : 17, y: 4)); shoe.addLine(to: CGPoint(x: -7, y: 4))
        shoe.addCurve(to: CGPoint(x: -10, y: 1), control1: CGPoint(x: -9, y: 4), control2: CGPoint(x: -10, y: 3))
        shoe.addLine(to: CGPoint(x: -10, y: female ? -0.5 : -1))
        shoe.addCurve(to: CGPoint(x: -7, y: female ? -3.5 : -4),
                      control1: CGPoint(x: -10, y: female ? -2.5 : -3), control2: CGPoint(x: -9, y: female ? -3.5 : -4))
        shoe.closeSubpath()
        if isDark(colorHex) { ctx.stroke(shoe, with: .color(.white.opacity(0.28)), lineWidth: 1.1) }
        ctx.fill(shoe, with: .color(color))
        if item.design == 4 {
            RunnerGeometry.line(&ctx, from: CGPoint(x: -3, y: -2), to: CGPoint(x: -3, y: -10), width: 8, color: color)
        }
        let trim = accent.map { far ? darkenedAccent($0) : $0 }
            ?? (far ? BrandPalette.shared.deep : RunStyle.orange)
        RunnerGeometry.line(&ctx, from: CGPoint(x: -10, y: 5), to: CGPoint(x: female ? 15.5 : 17, y: 5), width: 2.5, color: trim)
        if item.design == 2 {
            for x in [0.0, 3, 6] {
                RunnerGeometry.line(&ctx, from: CGPoint(x: x, y: -2.5), to: CGPoint(x: x+1, y: 0), width: 1, color: .white.opacity(far ? 0.3 : 0.6))
            }
        } else if item.design == 3 {
            RunnerGeometry.line(&ctx, from: CGPoint(x: -2, y: 0), to: CGPoint(x: 10, y: 0), width: 1.4, color: .white.opacity(far ? 0.3 : 0.7))
        }
    }

    private static func darkenedAccent(_ color: Color) -> Color {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        UIColor(color).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return Color(.sRGB, red: Double(red * 0.65), green: Double(green * 0.65),
                     blue: Double(blue * 0.65), opacity: Double(alpha))
    }

    static func isDark(_ hex: UInt32) -> Bool {
        Double((hex >> 16) & 255) * 0.21 + Double((hex >> 8) & 255) * 0.72 + Double(hex & 255) * 0.07 < 65
    }
}
