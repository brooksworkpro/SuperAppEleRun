import SwiftUI

struct BadgeEmblem: View {
    let badge: RunBadge
    private var design: BadgeDesign { BadgeDesign.design(for: badge) }
    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height)
            ZStack {
                if badge.earned && s >= 60 {
                    Ellipse().fill(RadialGradient(colors: [Color(hex: design.face.mid).opacity(0.35), .clear], center: .center, startRadius: 0, endRadius: s * 0.42))
                        .frame(width: s, height: s * 0.3).offset(y: s * 0.37)
                    if design.ribbons { ribbons(s) }
                }
                surface(s)
                mark(s).position(x: s / 2, y: s * design.shape.symbolCenter)
                if !badge.earned { lock(s) }
            }.frame(width: s, height: s).frame(maxWidth: .infinity, maxHeight: .infinity)
        }.aspectRatio(1, contentMode: .fit).accessibilityHidden(true)
    }
    private func surface(_ s: CGFloat) -> some View {
        let faceShape = MedalOutline(shape: design.shape == .rosette ? .circle : design.shape)
        return ZStack {
            MedalOutline(shape: design.shape).fill(metal).padding(s * 0.05)
            faceShape.fill(enamel(s)).overlay {
                faceShape.fill(LinearGradient(stops: [.init(color: .white.opacity(badge.earned ? 0.42 : 0.04), location: 0), .init(color: .clear, location: 0.46)], startPoint: .topLeading, endPoint: .bottomTrailing))
            }.overlay {
                faceShape.stroke(.black.opacity(0.3), lineWidth: s * 0.025).offset(y: -s * 0.016).clipShape(faceShape)
            }.overlay {
                if design.face.stars && badge.earned {
                    HStack(spacing: s * 0.12) { ForEach(0..<3) { _ in Circle().fill(Color(hex: 0xFFE08A)).frame(width: s * 0.022, height: s * 0.022) } }
                        .offset(y: -s * 0.21)
                }
            }.padding(s * 0.14)
        }
    }
    private var metal: LinearGradient {
        let stops = badge.earned ? (design.metal ?? .silver).stops : [.init(color: Color(hex: 0x3A3A3F), location: 0), .init(color: Color(hex: 0x161618), location: 1)]
        return LinearGradient(stops: stops, startPoint: UnitPoint(x: 0.2, y: 0), endPoint: UnitPoint(x: 0.8, y: 1))
    }
    private func enamel(_ s: CGFloat) -> AnyShapeStyle {
        let face = design.face
        if !badge.earned { return AnyShapeStyle(Color(hex: Contrast.mix(0x141416, toward: face.mid, amount: 0.1))) }
        let stops: [Gradient.Stop] = [.init(color: Color(hex: face.light), location: 0), .init(color: Color(hex: face.mid), location: face.angle == 150 ? 0.55 : 0.52), .init(color: Color(hex: face.deep), location: 1)]
        if let angle = face.angle {
            let a = angle * .pi / 180
            return AnyShapeStyle(LinearGradient(stops: stops, startPoint: UnitPoint(x: 0.5 - sin(a)/2, y: 0.5 + cos(a)/2), endPoint: UnitPoint(x: 0.5 + sin(a)/2, y: 0.5 - cos(a)/2)))
        }
        return AnyShapeStyle(RadialGradient(stops: stops, center: UnitPoint(x: 0.35, y: 0.28), startRadius: 0, endRadius: s * 0.65))
    }
    private func mark(_ s: CGFloat) -> some View {
        Group {
            if let text = badge.category == "Distance" ? badge.number : design.text {
                Text(text).font(.system(size: s * 0.32, weight: .heavy)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.4).frame(width: s * 0.57)
            } else {
                Image(systemName: design.symbol).font(.system(size: s * 0.34, weight: .bold))
            }
        }.foregroundStyle(Color(hex: badge.earned ? design.face.mark : 0x5A5A60))
    }
    private func lock(_ s: CGFloat) -> some View {
        Image(systemName: "lock.fill").font(.system(size: 10, weight: .semibold)).foregroundStyle(Color(hex: 0xA1A1A6))
            .frame(width: 24, height: 24).background(Color(hex: 0x1C1C1F), in: Circle())
            .overlay(Circle().strokeBorder(.white.opacity(0.12), lineWidth: 1))
            .position(x: s * 0.82, y: s * 0.82)
    }
    private func ribbons(_ s: CGFloat) -> some View {
        HStack(spacing: s * 0.08) {
            MedalRibbon().fill(Color(hex: design.face.mid)).rotationEffect(.degrees(16))
            MedalRibbon().fill(metal).rotationEffect(.degrees(-16))
        }.frame(width: s * 0.46, height: s * 0.42).offset(y: s * 0.25)
    }
}

private struct MedalRibbon: Shape {
    func path(in rect: CGRect) -> Path {
        Path { p in
            p.move(to: .zero); p.addLine(to: CGPoint(x: rect.width, y: 0))
            p.addLine(to: CGPoint(x: rect.width, y: rect.height))
            p.addLine(to: CGPoint(x: rect.midX, y: rect.height * 0.8))
            p.addLine(to: CGPoint(x: 0, y: rect.height)); p.closeSubpath()
        }
    }
}
