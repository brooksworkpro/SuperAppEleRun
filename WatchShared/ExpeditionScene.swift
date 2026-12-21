import SwiftUI

/// Illustration, not topography. Each silhouette has a summit at (200, 80)
/// in the same 400 × 272 space. The light follows the illustrated trail.
struct ExpeditionScene: View, Animatable, Equatable {
    let peak: ExpeditionPeak
    var lamp: UInt32 = 0xFF7C34
    nonisolated var progress: Double
    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    private struct Landscape {
        let zenith: Color
        let horizon: Color
        let ridge: Color
        let shadow: Color
        let profile: [Double]
        let snow: Double

        init(_ top: UInt32, _ light: UInt32, _ face: UInt32, _ dark: UInt32,
             _ heights: [Double], snow: Double = 0) {
            zenith = Color(hex: top)
            horizon = Color(hex: light)
            ridge = Color(hex: face)
            shadow = Color(hex: dark)
            profile = heights
            self.snow = snow
        }
    }

    private var terrain: Landscape {
        switch peak {
        case .primrose: Landscape(0x282449, 0xFFBB78, 0x518778, 0x061E26,
            [191,176,170,156,134,111,97,90,80,82,89,98,112,133,147,155,161])
        case .arthur: Landscape(0x241D42, 0xF9915F, 0xA7655C, 0x260F2D,
            [180,171,164,162,149,123,116,85,80,101,113,150,158,137,137,169,173])
        case .scafell: Landscape(0x161D43, 0xFFA882, 0x7F6794, 0x171630,
            [192,148,139,146,120,127,93,91,80,99,115,104,120,142,150,164,157])
        case .wyddfa: Landscape(0x182448, 0x83D9C9, 0x459497, 0x072130,
            [198,169,154,164,135,125,111,106,80,102,115,144,134,169,164,184,190])
        case .nevis: Landscape(0x2D1D45, 0xF99F7C, 0x9A7291, 0x251B39,
            [170,146,152,130,129,99,92,87,80,87,130,133,170,184,163,184,192], snow: 111)
        case .fuji: Landscape(0x191336, 0xFF967C, 0x7F5E95, 0x240F39,
            [206,198,187,174,159,139,112,82,80,84,111,135,153,170,184,197,205], snow: 130)
        case .kilimanjaro: Landscape(0x391539, 0xFFAC53, 0xB45848, 0x290D24,
            [201,191,170,153,126,104,94,90,80,81,90,99,119,151,159,171,187], snow: 103)
        case .everest: Landscape(0x040D2B, 0x7ACCFF, 0x4282B1, 0x091533,
            [163,161,137,145,116,132,113,96,80,109,114,147,137,117,149,164,155], snow: 158)
        }
    }

    var body: some View {
        let land = terrain
        let amount = min(1, max(0, progress))
        return Canvas { context, size in
            context.scaleBy(x: size.width / 400, y: size.height / 272)
            sky(&context, land)
            for layer in 0..<3 { foothills(&context, land, layer: layer) }
            if peak == .primrose { skyline(&context, land) }
            mountain(&context, land)
            foothills(&context, land, layer: 3)
            let base = Path(CGRect(x: 0, y: 152, width: 400, height: 120))
            context.fill(base, with: .linearGradient(Gradient(colors: [.clear, Color(hex: 0x08080F)]),
                                                     startPoint: CGPoint(x: 0, y: 152), endPoint: CGPoint(x: 0, y: 272)))
            trail(&context, amount)
        }.aspectRatio(400.0 / 272, contentMode: .fit).clipped()
            .accessibilityHidden(true).allowsHitTesting(false)
    }

    private func sky(_ context: inout GraphicsContext, _ land: Landscape) {
        let field = Path(CGRect(x: 0, y: 0, width: 400, height: 272))
        let sun = CGPoint(x: peak.position.isMultiple(of: 2) ? 309 : 91, y: 102)
        context.fill(field, with: .linearGradient(Gradient(colors: [land.zenith, land.horizon]),
                                                  startPoint: .zero, endPoint: CGPoint(x: 0, y: 161)))
        let glow = Gradient(colors: [Color(hex: 0xFFF1B7).opacity(0.95), land.horizon.opacity(0.42), .clear])
        context.fill(field, with: .radialGradient(glow, center: sun, startRadius: 15, endRadius: 116))
        context.fill(Path(ellipseIn: CGRect(x: sun.x - 19, y: sun.y - 19, width: 38, height: 38)),
                     with: .color(Color(hex: 0xFFF1CA)))
        for i in 0..<47 {
            let x = Double((i * 139 + i * i * 23) % 397)
            let y = Double((i * 67 + i * i * 37) % 71)
            let r = i.isMultiple(of: 7) ? 1.6 : 0.85
            context.fill(Path(ellipseIn: CGRect(x: x, y: y + 2, width: r, height: r)), with: .color(.white.opacity(0.48)))
        }
        for i in 0..<14 {
            let x = Double((i * 97) % 419)
            let y = 89 + 34 * sin(Double(i) * 1.73)
            let width = 65 + 57 * cos(Double(i) * 5.2)
            let mist = Path(ellipseIn: CGRect(x: x - width, y: y, width: 2 * width, height: 0.7 + Double(i % 4)))
            context.fill(mist, with: .color(.white.opacity(0.095)))
        }
    }

    private func foothills(_ context: inout GraphicsContext, _ land: Landscape, layer: Int) {
        let depth = Double(layer)
        var ridge = Path()
        ridge.move(to: CGPoint(x: 0, y: 272))
        for i in 0...400 {
            let x = Double(i)
            let offset = x + Double(peak.position * 37 + layer * 91)
            let dip = 1 - abs(x - 200) / 200
            let detail = 7 * cos(offset * 0.07) + 3 * sin(offset * 0.21) + 1.4 * cos(0.68 * offset)
            let broad = 9 * sin(offset * 0.044) + 11 * cos(0.027 * offset)
            let softness = peak == .primrose ? 0.15 : 1.0
            let y = layer == 3 ? min(272, 202 + dip * 98 + detail * 0.46) :
                116 + depth * 25 + dip * 42 + (broad + detail) * softness
            ridge.addLine(to: CGPoint(x: x, y: y))
        }
        ridge.addLine(to: CGPoint(x: 400, y: 272))
        ridge.closeSubpath()
        let haze = Gradient(colors: [land.shadow.opacity(0.28 + depth * 0.23), land.horizon.opacity(0.74)])
        context.fill(ridge, with: .linearGradient(haze, startPoint: CGPoint(x: 0, y: 90 + depth * 28),
                                                 endPoint: CGPoint(x: 0, y: 170 + depth * 28)))
    }

    private func skyline(_ context: inout GraphicsContext, _ land: Landscape) {
        var city = Path()
        for i in 0..<82 {
            let h = 17 + 8 * sin(Double(i) * 1.84) + 7 * sin(Double(i) * 0.66)
            city.addRect(CGRect(x: Double(i) * 5, y: 168 - h, width: 6, height: h + 22))
        }
        city.addLines([CGPoint(x: 39, y: 154), CGPoint(x: 48, y: 95), CGPoint(x: 55, y: 154)])
        city.closeSubpath()
        city.addRect(CGRect(x: 374, y: 123, width: 10, height: 42))
        city.addLines([CGPoint(x: 374, y: 123), CGPoint(x: 379, y: 108), CGPoint(x: 384, y: 123)])
        city.closeSubpath()
        context.fill(city, with: .color(land.shadow.opacity(0.61)))
        let wheel = Path(ellipseIn: CGRect(x: 322, y: 110, width: 48, height: 48))
        context.stroke(wheel, with: .color(land.shadow.opacity(0.64)), lineWidth: 1.7)
        for i in 0..<14 {
            let a = Double(i) * .pi / 7
            var spoke = Path()
            spoke.move(to: CGPoint(x: 346, y: 134))
            spoke.addLine(to: CGPoint(x: 346 + 24 * cos(a), y: 134 + 24 * sin(a)))
            context.stroke(spoke, with: .color(land.shadow.opacity(0.42)), lineWidth: 0.65)
        }
    }

    private func mountain(_ context: inout GraphicsContext, _ land: Landscape) {
        let smooth = peak == .primrose || peak == .fuji
        var edge: [CGPoint] = []
        for i in 0...400 {
            let x = Double(i)
            let slot = min(15, i / 25)
            let f = (x - Double(slot * 25)) / 25
            let y = land.profile[slot] * (1 - f) + land.profile[slot + 1] * f
            let rough = sin(x * 0.41) * 1.8 + sin(x * 1.39) * 0.9 + cos(x * 0.09) * 2.3
            edge.append(CGPoint(x: x, y: max(80, y + (smooth ? 0.14 : 1) * rough * min(1, abs(x - 200) / 12))))
        }
        var body = Path()
        body.addLines(edge)
        body.addLine(to: CGPoint(x: 400, y: 272))
        body.addLine(to: CGPoint(x: 0, y: 272))
        body.closeSubpath()
        let tint = Gradient(colors: [land.ridge, land.shadow, land.shadow])
        context.fill(body, with: .linearGradient(tint, startPoint: CGPoint(x: 164, y: 74), endPoint: CGPoint(x: 216, y: 258)))
        var clipped = context
        clipped.clip(to: body)
        if land.snow > 0 {
            var cap = Path()
            cap.move(to: .zero)
            for i in 0...200 {
                let x = Double(i * 2)
                let cut = land.snow + 7 * sin(x * 0.12) + 6 * sin(x * 0.35) + 1.7 * cos(x * 0.81)
                cap.addLine(to: CGPoint(x: x, y: cut))
            }
            cap.addLine(to: CGPoint(x: 400, y: 0))
            cap.closeSubpath()
            clipped.fill(cap, with: .linearGradient(Gradient(colors: [.white, land.horizon.opacity(0.38)]),
                                                     startPoint: CGPoint(x: 180, y: 80), endPoint: CGPoint(x: 214, y: land.snow + 22)))
        }
        let east = peak.position.isMultiple(of: 2)
        if peak == .primrose { clipped.opacity = 0.24 }
        for n in 0..<40 {
            let x = Double(n * 10)
            let a = edge[n * 10], b = edge[(n + 1) * 10]
            let offset = (x - 200) * 0.6 + 18 * sin(x * 0.09)
            let length = 41 + 80 * abs(sin(x * 0.51))
            var face = Path()
            face.addLines([a, b, CGPoint(x: x + offset * 0.34 + 7, y: b.y + length * 0.38),
                           CGPoint(x: x + offset, y: a.y + length)])
            face.closeSubpath()
            let lit = (a.y > b.y) != east
            let shade = lit ? land.horizon.opacity(0.29) : land.shadow.opacity(0.68)
            clipped.fill(face, with: .linearGradient(Gradient(colors: [shade, .clear]), startPoint: a,
                                                       endPoint: CGPoint(x: x + offset, y: a.y + length)))
        }
        if peak == .primrose { clipped.opacity = 0.45 }
        var divide = Path()
        let direction = east ? -1.0 : 1.0
        let side = east ? 0.0 : 400.0
        divide.addLines([edge[200], CGPoint(x: 200 - direction * 12, y: 97), CGPoint(x: 200, y: 109),
                         CGPoint(x: 200 - direction * 9, y: 125), CGPoint(x: 200 + direction * 48, y: 194),
                         CGPoint(x: side, y: 236), CGPoint(x: side, y: 50)])
        clipped.fill(divide, with: .color(land.shadow.opacity(0.47)))
        var rim = Path()
        rim.addLines(edge)
        context.stroke(rim, with: .color(land.horizon.opacity(0.52)), lineWidth: 0.9)
    }

    private func trail(_ context: inout GraphicsContext, _ amount: Double) {
        // Keep the trail and marker legible at wrist size without changing the phone art.
        #if os(watchOS)
        let weight = 1.6
        #else
        let weight = 1.0
        #endif
        var path = Path()
        path.move(to: CGPoint(x: 186, y: 254))
        path.addCurve(to: CGPoint(x: 166, y: 211), control1: CGPoint(x: 312, y: 232), control2: CGPoint(x: 84, y: 239))
        path.addCurve(to: CGPoint(x: 210, y: 167), control1: CGPoint(x: 207, y: 197), control2: CGPoint(x: 301, y: 191))
        path.addCurve(to: CGPoint(x: 191, y: 132), control1: CGPoint(x: 141, y: 150), control2: CGPoint(x: 148, y: 151))
        path.addCurve(to: CGPoint(x: 200, y: 80), control1: CGPoint(x: 250, y: 111), control2: CGPoint(x: 188, y: 103))
        context.stroke(path, with: .color(.white.opacity(0.59)), style: StrokeStyle(lineWidth: 1.5 * weight, lineCap: .round, dash: [2 * weight, 5 * weight]))
        let lit = path.trimmedPath(from: 0, to: amount)
        let ember = Color(hex: lamp)
        let point = amount > 0 ? (lit.currentPoint ?? CGPoint(x: 200, y: 80)) : CGPoint(x: 186, y: 254)
        var glow = context
        glow.addFilter(.blur(radius: 5))
        glow.stroke(lit, with: .color(ember), lineWidth: 7)
        let light = Gradient(colors: [Color(hex: 0xFFF9D5), ember])
        context.stroke(lit, with: .linearGradient(light, startPoint: point, endPoint: CGPoint(x: 186, y: 260)),
                       style: StrokeStyle(lineWidth: 2.6 * weight, lineCap: .round))
        let marker = CGRect(x: point.x - 4 * weight, y: point.y - 4 * weight, width: 8 * weight, height: 8 * weight)
        context.fill(Path(ellipseIn: marker), with: .color(.white))
        context.stroke(Path(ellipseIn: marker.insetBy(dx: -4 * weight, dy: -4 * weight)),
                       with: .color(.white.opacity(0.8)), lineWidth: 1.2 * weight)
        if amount >= 1 {
            let ring = Path(ellipseIn: marker.insetBy(dx: -36, dy: -36))
            context.fill(ring, with: .radialGradient(Gradient(colors: [.white.opacity(0.64), .clear]),
                                                     center: point, startRadius: 0, endRadius: 38))
        }
        context.fill(Path(CGRect(x: 199.2, y: 50, width: 1.6, height: 29)), with: .color(.white))
        var flag = Path()
        flag.addLines([CGPoint(x: 201, y: 50), CGPoint(x: 224, y: 56), CGPoint(x: 201, y: 62)])
        flag.closeSubpath()
        context.fill(flag, with: .color(amount >= 1 ? ember : .white.opacity(0.88)))
    }
}
