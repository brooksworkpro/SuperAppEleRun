import SwiftUI

/// Distant ridges sit between the sky and the summit. Their silhouettes stay
/// fixed as the light changes. No frame clock, sensor input or image downloads.
struct ClimbRidges: View {
    let time: ClimbTime

    private struct Ridge {
        let ridge: Path
        let facets: Path
        let horizon: Path

        /// Edge heights relative to the summit, from left to right.
        init(_ heights: [Double], seed: Double) {
            let trail = ClimbTrail.shared
            let width = trail.space[0]
            let start = trail.summit.y
            var edge = Path()
            var faces = Path()
            var last = CGPoint.zero
            let samples = 804
            for i in 0...samples {
                let t = Double(i) / Double(samples)
                let key = t * Double(heights.count - 1)
                let n = min(Int(key), heights.count - 2)
                let base = heights[n] + (heights[n + 1] - heights[n]) * (key - Double(n))
                let x = t * width
                let detail = 3.1 * sin(x * 0.27 + seed) + 1.8 * sin(x * 0.59 - seed)
                    + sin(x * 1.19) + 0.55 * sin(x * 2.31 + seed) + 0.4 * cos(x * 4.83)
                let point = CGPoint(x: x, y: start + base + detail)
                if i == 0 {
                    edge.move(to: point)
                } else {
                    edge.addLine(to: point)
                    if point.y > last.y {
                        let depth = 9 + 4 * cos(x * 0.12) + 5 * sin(x * 0.42 + seed)
                        faces.move(to: last)
                        faces.addLine(to: point)
                        faces.addLine(to: CGPoint(x: x + depth * 0.44, y: point.y + depth))
                        faces.closeSubpath()
                    }
                }
                last = point
            }
            horizon = edge
            edge.addLine(to: CGPoint(x: width, y: start + 160))
            edge.addLine(to: CGPoint(x: 0, y: start + 160))
            edge.closeSubpath()
            ridge = edge
            facets = faces
        }
    }

    private static let ranges = [
        Ridge([19, 6, 20, 15, 34, 45, 30, 53, 61, 63, 48, 45, 22, 32, 8, -3, 17, 12, 28], seed: 1.2),
        Ridge([22, 39, 26, 48, 43, 61, 69, 67, 73, 52, 68, 48, 54, 34, 47, 23, 3], seed: 4.7),
        Ridge([40, 46, 67, 59, 82, 94, 81, 91, 96, 80, 90, 76, 61, 53, 33], seed: 7.8)
    ]

    private var colors: (rock: Color, haze: Color) {
        switch time {
        case .morning: (Color(hex: 0x39263F), Color(hex: 0xFFA67A))
        case .day: (Color(hex: 0x102F49), Color(hex: 0x98D4E6))
        case .evening: (Color(hex: 0x3B102A), Color(hex: 0xFF984C))
        case .night: (Color(hex: 0x030D20), Color(hex: 0x41768C))
        }
    }

    var body: some View {
        let shades = colors
        let ranges = Self.ranges
        let summit = ClimbTrail.shared.summit
        let width = ClimbTrail.shared.space[0]
        return Canvas { context, size in
            context.scaleBy(x: size.width / width, y: size.width / width)
            for (i, layer) in ranges.enumerated() {
                let y = summit.y + Double(i) * 22
                let opacity = 0.44 + Double(i) * 0.19
                let mist = Gradient(colors: [shades.rock.opacity(opacity), shades.haze.opacity(0.74)])
                context.fill(layer.ridge, with: .linearGradient(mist, startPoint: CGPoint(x: 0, y: y),
                                                               endPoint: CGPoint(x: 0, y: y + 63)))
                context.fill(layer.facets, with: .color(shades.haze.opacity(0.27)))
                context.stroke(layer.horizon, with: .color(shades.haze.opacity(0.39)), lineWidth: 0.5)
            }
        }.accessibilityHidden(true)
    }
}
