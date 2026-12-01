import SwiftUI

/// Original Rork medal outlines, with a fine bevel and inner engraving.
struct MedalOutline: Shape {
    let shape: MedalShape
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * w, y: rect.minY + y * h) }
        func polygon(_ points: [CGPoint]) -> Path {
            var path = Path(); path.addLines(points); path.closeSubpath(); return path
        }
        func radial(_ count: Int, _ radius: (Int, Double) -> Double) -> Path {
            polygon((0..<count).map { i in
                let a = Double(i) / Double(count) * 2 * .pi - .pi / 2
                let r = radius(i, a)
                return p(0.5 + cos(a) * r * 0.5, 0.5 + sin(a) * r * 0.5)
            })
        }
        switch shape {
        case .circle: return Path(ellipseIn: rect.insetBy(dx: w * 0.04, dy: h * 0.04))
        case .roundedSquare: return Path(roundedRect: rect.insetBy(dx: w * 0.07, dy: h * 0.07), cornerRadius: w * 0.24, style: .continuous)
        case .hexagon: return radial(6) { _, _ in 0.98 }
        case .octagon:
            return polygon((0..<8).map { i in
                let a = Double(i) / 8 * 2 * .pi + .pi / 8
                return p(0.5 + cos(a) * 0.47, 0.5 + sin(a) * 0.47)
            })
        case .star:
            return polygon((0..<10).map { i in
                let a = Double(i) / 10 * 2 * .pi - .pi / 2
                let r: Double = i.isMultiple(of: 2) ? 0.5 : 0.27
                return p(0.5 + cos(a) * r, 0.54 + sin(a) * r)
            })
        case .burst: return radial(32) { i, _ in i.isMultiple(of: 2) ? 1 : 0.84 }
        case .scallop: return radial(180) { _, a in 0.92 + 0.07 * cos(12 * a) }
        case .gem: return polygon([p(0.26, 0.1), p(0.74, 0.1), p(0.97, 0.38), p(0.5, 0.95), p(0.03, 0.38)])
        case .pennant: return polygon([p(0.14, 0.06), p(0.86, 0.06), p(0.86, 0.94), p(0.5, 0.76), p(0.14, 0.94)])
        case .shield:
            var path = Path(); path.move(to: p(0.5, 0.04))
            path.addQuadCurve(to: p(0.9, 0.16), control: p(0.72, 0.15)); path.addLine(to: p(0.9, 0.48))
            path.addQuadCurve(to: p(0.5, 0.97), control: p(0.88, 0.8))
            path.addQuadCurve(to: p(0.1, 0.48), control: p(0.12, 0.8)); path.addLine(to: p(0.1, 0.16))
            path.addQuadCurve(to: p(0.5, 0.04), control: p(0.28, 0.15)); path.closeSubpath(); return path
        case .heart:
            var path = Path(); path.move(to: p(0.5, 0.94))
            path.addCurve(to: p(0.04, 0.36), control1: p(0.2, 0.74), control2: p(0.04, 0.58))
            path.addCurve(to: p(0.5, 0.2), control1: p(0.04, 0.08), control2: p(0.38, 0.02))
            path.addCurve(to: p(0.96, 0.36), control1: p(0.62, 0.02), control2: p(0.96, 0.08))
            path.addCurve(to: p(0.5, 0.94), control1: p(0.96, 0.58), control2: p(0.8, 0.74))
            path.closeSubpath(); return path
        }
    }
}

struct BadgeEmblem: View {
    let badge: RunBadge
    private var design: BadgeDesign { BadgeDesign.design(for: badge) }

    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height)
            ZStack {
                surface(size: s)
                mark(size: s).position(x: s / 2, y: s * design.shape.symbolCenter)
                if !badge.earned {
                    Image(systemName: "lock.fill").font(.system(size: s * 0.13, weight: .bold))
                        .foregroundStyle(.white.opacity(0.9)).padding(s * 0.05)
                        .background(.black.opacity(0.45), in: Circle()).position(x: s / 2, y: s * 0.8)
                }
            }.frame(width: s, height: s).frame(maxWidth: .infinity, maxHeight: .infinity)
        }.aspectRatio(1, contentMode: .fit).accessibilityHidden(true)
    }

    private func surface(size s: CGFloat) -> some View {
        let outline = MedalOutline(shape: design.shape)
        let top = Color(hex: badge.earned ? design.top : 0x5C5C63)
        let bottom = Color(hex: badge.earned ? design.bottom : 0x2B2B30)
        return outline.fill(LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom))
            .overlay {
                outline.stroke(LinearGradient(colors: [.white.opacity(badge.earned ? 0.6 : 0.25), .black.opacity(0.3)], startPoint: .top, endPoint: .bottom), lineWidth: s * 0.045).clipShape(outline)
            }
            .overlay {
                outline.stroke(.white.opacity(badge.earned ? 0.35 : 0.12), lineWidth: max(1, s * 0.012))
                    .scaleEffect(0.8, anchor: UnitPoint(x: 0.5, y: design.shape.symbolCenter))
            }
            .overlay {
                Ellipse().fill(LinearGradient(colors: [.white.opacity(badge.earned ? 0.3 : 0.08), .clear], startPoint: .top, endPoint: .bottom))
                    .frame(width: s * 0.9, height: s * 0.5).offset(x: -s * 0.08, y: -s * 0.28).clipShape(outline)
            }
    }

    @ViewBuilder private func mark(size s: CGFloat) -> some View {
        Group {
            if let text = badge.category == "Distance" ? badge.number : design.text {
                VStack(spacing: -s * 0.02) {
                    if !design.symbol.isEmpty && text.count <= 3 {
                        Image(systemName: design.symbol).font(.system(size: s * 0.12, weight: .bold))
                    }
                    Text(text).font(.system(size: s * (text.count <= 2 ? 0.3 : text.count == 3 ? 0.24 : 0.19), weight: .bold))
                        .minimumScaleFactor(0.5).lineLimit(1)
                }.frame(width: s * 0.6)
            } else {
                Image(systemName: design.symbol).font(.system(size: s * design.shape.symbolScale, weight: .semibold))
                    .symbolRenderingMode(.hierarchical)
            }
        }.foregroundStyle(.white.opacity(badge.earned ? 1 : 0.35))
            .shadow(color: .black.opacity(0.3), radius: s * 0.02, y: s * 0.015)
    }
}

struct TierEmblem: View {
    var tier: JourneyTier = RewardJourney.tiers[0]
    var locked = false
    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height)
            let outline = MedalOutline(shape: .gem)
            let top = locked ? Color(hex: 0x5C5C63) : tier.color
            let edge = Color(hex: locked ? 0x2B2B30 : tier.edge)
            ZStack {
                outline.fill(LinearGradient(colors: [top.opacity(0.95), top, edge], startPoint: .top, endPoint: .bottom))
                facets.clipShape(outline)
                outline.stroke(edge.opacity(0.9), lineWidth: max(1, s * 0.02))
                Image(systemName: locked ? "lock.fill" : "waveform.path.ecg")
                    .font(.system(size: s * 0.26, weight: .bold)).foregroundStyle(.white.opacity(locked ? 0.6 : 1))
                    .offset(y: -s * 0.04)
            }.frame(width: s, height: s).frame(maxWidth: .infinity, maxHeight: .infinity)
        }.aspectRatio(1, contentMode: .fit).accessibilityHidden(true)
    }
    private var facets: some View {
        Canvas { ctx, size in
            func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * size.width, y: y * size.height) }
            var lines = Path(); lines.move(to: p(0.03, 0.38)); lines.addLine(to: p(0.97, 0.38))
            let pairs = [(p(0.26, 0.1), p(0.36, 0.38)), (p(0.5, 0.1), p(0.36, 0.38)),
                         (p(0.5, 0.1), p(0.64, 0.38)), (p(0.74, 0.1), p(0.64, 0.38)),
                         (p(0.36, 0.38), p(0.5, 0.95)), (p(0.64, 0.38), p(0.5, 0.95)),
                         (p(0.16, 0.38), p(0.5, 0.95)), (p(0.84, 0.38), p(0.5, 0.95))]
            for (a, b) in pairs { lines.move(to: a); lines.addLine(to: b) }
            ctx.stroke(lines, with: .color(.white.opacity(0.28)), lineWidth: max(0.6, size.width * 0.008))
            var light = Path(); light.addLines([p(0.26, 0.1), p(0.5, 0.1), p(0.36, 0.38), p(0.03, 0.38)]); light.closeSubpath()
            ctx.fill(light, with: .color(.white.opacity(0.22)))
            var dark = Path(); dark.addLines([p(0.64, 0.38), p(0.97, 0.38), p(0.5, 0.95)]); dark.closeSubpath()
            ctx.fill(dark, with: .color(.black.opacity(0.18)))
        }
    }
}
