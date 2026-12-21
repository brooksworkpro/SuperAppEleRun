import SwiftUI

/// Distant ridges sit between the sky and the summit. Their silhouettes stay
/// fixed as the light changes. No frame clock, sensor input or image downloads.
struct ClimbRidges: View {
    let time: ClimbTime
    var mountain = MountainRange.ember
    var light = SummitLight.normal

    private struct Ridge {
        let ridge: Path
        let facets: Path
        let horizon: Path

        /// Edge heights relative to the summit, from left to right.
        init(_ heights: [Double], seed: Double, roughness: Double = 1, pines: Bool = false) {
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
                let tree = pines ? (1 - abs(Double(i % 9) - 4) / 4) * (9 + 5 * cos(Double(i / 9))) : 0
                let point = CGPoint(x: x, y: start + base + detail * roughness - tree)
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

    private static let pine = [
        Ridge([10,23,8,50,25,60,52,61,25,2,29], seed: 3.4),
        Ridge([20,44,49,63,76,67,52,42,20,15], seed: 2.1, roughness: 0.6, pines: true),
        Ridge([42,63,69,94,98,87,88,56,39], seed: 0.5, roughness: 0.7, pines: true)
    ]
    private static let canyon = [
        Ridge([-7,-7,-4,39,37,50,52,55,46,42,34,9,9,13,0,0], seed: 3, roughness: 0.38),
        Ridge([26,26,29,55,57,63,64,76,58,43,44,19,20], seed: 4, roughness: 0.45),
        Ridge([42,45,71,78,88,85,91,83,76,70,67,44,42], seed: 5, roughness: 0.32)
    ]
    private static let glacier = [
        Ridge([28,-18,11,1,54,29,69,43,65,27,54,-9,15,-16,14], seed: 1.5, roughness: 1.15),
        Ridge([1,37,46,18,68,57,70,76,46,26,52,39,22], seed: 6.1),
        Ridge([54,31,72,65,85,96,70,75,41,61], seed: 3.8)
    ]
    private var silhouettes: [Ridge] {
        switch mountain {
        case .ember: Self.ranges
        case .pine: Self.pine
        case .canyon: Self.canyon
        case .glacier: Self.glacier
        }
    }

    private var colors: (rock: Color, haze: Color) {
        switch mountain {
        case .pine: return (Color(hex: 0x041E22), Color(hex: time == .night ? 0x207467 : 0x7BD4AB))
        case .canyon: return (Color(hex: 0x431823), Color(hex: time == .night ? 0x974E49 : 0xFFA451))
        case .glacier: return (Color(hex: 0x09274A), Color(hex: time == .night ? 0x4BA9CF : 0xDBF9FF))
        case .ember: break
        }
        return switch time {
        case .morning: (Color(hex: 0x39263F), Color(hex: 0xFFA67A))
        case .day: (Color(hex: 0x102F49), Color(hex: 0x98D4E6))
        case .evening: (Color(hex: 0x3B102A), Color(hex: 0xFF984C))
        case .night: (Color(hex: 0x030D20), Color(hex: 0x41768C))
        }
    }

    var body: some View {
        let shades = colors
        let ranges = silhouettes
        let ice = mountain == .glacier
        let sky = light
        let summit = ClimbTrail.shared.summit
        let width = ClimbTrail.shared.space[0]
        return Canvas { context, size in
            context.scaleBy(x: size.width / width, y: size.width / width)
            if sky != .normal {
                let tint = sky == .aurora ? Color(hex: 0x33F4CD) : Color(hex: 0xFFBC62)
                let area = Path(CGRect(x: 0, y: summit.y - 120, width: width, height: 210))
                let glow = Gradient(colors: [.clear, tint.opacity(0.17), tint.opacity(0.58), .clear])
                context.fill(area, with: .linearGradient(glow, startPoint: CGPoint(x: 0, y: summit.y - 120),
                                                         endPoint: CGPoint(x: 0, y: summit.y + 90)))
                if sky == .aurora {
                    let ribbon = Gradient(colors: [tint.opacity(0.55), Color(hex: 0x77B8FF).opacity(0.24), .clear])
                    for index in 0..<201 {
                        let x = Double(index) * 2
                        let y = Double(summit.y) + 13 * sin(x * 0.032) - 27 * cos(x * 0.017)
                        let height = 68 + 19 * sin(x * 0.129) + 16 * cos(x * 0.49)
                        let start = CGPoint(x: x, y: y), end = CGPoint(x: x + 14, y: y - height)
                        var ray = Path()
                        ray.move(to: start)
                        ray.addLine(to: end)
                        context.stroke(ray, with: .linearGradient(ribbon, startPoint: start, endPoint: end), lineWidth: 2)
                    }
                }
            }
            for (i, layer) in ranges.enumerated() {
                let y = summit.y + Double(i) * 22
                let opacity = 0.44 + Double(i) * 0.19
                let mist = Gradient(colors: [shades.rock.opacity(opacity), shades.haze.opacity(0.74)])
                context.fill(layer.ridge, with: .linearGradient(mist, startPoint: CGPoint(x: 0, y: y),
                                                               endPoint: CGPoint(x: 0, y: y + 63)))
                context.fill(layer.facets, with: .color(shades.haze.opacity(ice ? 0.78 : 0.27)))
                context.stroke(layer.horizon, with: .color(shades.haze.opacity(0.39)), lineWidth: ice ? 1.5 : 0.5)
            }
        }.accessibilityHidden(true)
    }
}
