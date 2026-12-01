import SwiftUI

/// Precision-cut silhouettes shared by the collection and the award detail.
struct MedalSilhouette: InsettableShape {
    let kind: String
    var insetAmount: CGFloat = 0

    func inset(by amount: CGFloat) -> MedalSilhouette {
        var copy = self
        copy.insetAmount += amount
        return copy
    }

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: insetAmount, dy: insetAmount)
        switch kind {
        case "hexagon.fill":
            return polygon(in: r, points: 6, innerRadius: nil, rotation: -.pi / 2)
        case "star.fill":
            return polygon(in: r, points: 5, innerRadius: 0.55, rotation: -.pi / 2)
        case "seal.fill":
            return polygon(in: r, points: 16, innerRadius: 0.90, rotation: -.pi / 2)
        case "shield.fill":
            return shield(in: r)
        case "diamond.fill":
            var path = Path()
            let points: [CGPoint] = [CGPoint(x: 0.23, y: 0.10), CGPoint(x: 0.77, y: 0.10),
                CGPoint(x: 1, y: 0.38), CGPoint(x: 0.5, y: 0.94), CGPoint(x: 0, y: 0.38)]
            path.addLines(points.map { CGPoint(x: r.minX + $0.x * r.width, y: r.minY + $0.y * r.height) })
            path.closeSubpath()
            return path
        case "app.fill":
            return Path(roundedRect: r, cornerRadius: r.width * 0.22)
        default:
            return Path(ellipseIn: r)
        }
    }

    private func polygon(in rect: CGRect, points: Int, innerRadius: CGFloat?, rotation: Double) -> Path {
        let count = innerRadius == nil ? points : points * 2
        let vertices = (0..<count).map { index -> CGPoint in
            let angle = Double(index) * 2 * .pi / Double(count) + rotation
            let radius: CGFloat = index.isMultiple(of: 2) ? 1 : (innerRadius ?? 1)
            return CGPoint(x: rect.midX + cos(angle) * rect.width * 0.5 * radius,
                           y: rect.midY + sin(angle) * rect.height * 0.5 * radius)
        }
        var path = Path()
        path.addLines(vertices)
        path.closeSubpath()
        return path
    }

    private func shield(in r: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: r.midX, y: r.minY))
        path.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY + r.height * 0.14),
                          control: CGPoint(x: r.midX + r.width * 0.28, y: r.minY + r.height * 0.12))
        path.addCurve(to: CGPoint(x: r.midX, y: r.maxY),
                      control1: CGPoint(x: r.maxX, y: r.minY + r.height * 0.70),
                      control2: CGPoint(x: r.maxX - r.width * 0.06, y: r.minY + r.height * 0.80))
        path.addCurve(to: CGPoint(x: r.minX, y: r.minY + r.height * 0.14),
                      control1: CGPoint(x: r.minX + r.width * 0.06, y: r.minY + r.height * 0.80),
                      control2: CGPoint(x: r.minX, y: r.minY + r.height * 0.70))
        path.addQuadCurve(to: CGPoint(x: r.midX, y: r.minY),
                          control: CGPoint(x: r.midX - r.width * 0.28, y: r.minY + r.height * 0.12))
        path.closeSubpath()
        return path
    }
}

struct BadgeEmblem: View {
    let badge: RunBadge

    private var alloy: Color {
        guard badge.earned else { return Color(red: 0.50, green: 0.54, blue: 0.59) }
        if badge.category == "Heart" { return Color(red: 0.81, green: 0.64, blue: 0.58) }
        let finishes: [Color] = [Color(red: 0.88, green: 0.76, blue: 0.57),
            Color(red: 0.71, green: 0.80, blue: 0.85), Color(red: 0.64, green: 0.75, blue: 0.69),
            Color(red: 0.86, green: 0.68, blue: 0.51)]
        let index = badge.id.utf8.reduce(0) { $0 + Int($1) } % finishes.count
        return finishes[index]
    }

    var body: some View {
        GeometryReader { geometry in
            let side = min(geometry.size.width, geometry.size.height)
            ZStack {
                MachinedMedal(kind: badge.shape, alloy: alloy, earned: badge.earned)
                mark(size: side)
                if !badge.earned {
                    Image(systemName: "lock.fill")
                        .font(.system(size: max(8, side * 0.08), weight: .medium))
                        .foregroundStyle(Color(white: 0.76))
                        .offset(y: side * 0.29)
                }
            }
            .padding(side * 0.055)
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder private func mark(size: CGFloat) -> some View {
        let metalInk = badge.earned ? Color(red: 0.98, green: 0.96, blue: 0.90) : Color(white: 0.68)
        Group {
            if let number = badge.number {
                VStack(spacing: size * 0.025) {
                    Image(systemName: badge.symbol).font(.system(size: size * 0.11, weight: .medium))
                    Text(number).font(.system(size: size * (number.count > 3 ? 0.22 : 0.29), weight: .medium))
                        .tracking(-size * 0.012).monospacedDigit()
                }
            } else {
                Image(systemName: badge.symbol).font(.system(size: size * 0.27, weight: .medium))
            }
        }
        .foregroundStyle(metalInk)
        .shadow(color: .black.opacity(0.65), radius: 0.6, y: 1)
        .offset(y: badge.earned ? 0 : -size * 0.015)
    }
}

struct MachinedMedal: View {
    let kind: String
    let alloy: Color
    var earned = true

    var body: some View {
        GeometryReader { geometry in
            let side = min(geometry.size.width, geometry.size.height)
            let shape = MedalSilhouette(kind: kind)
            ZStack {
                shape.fill(Color(white: 0.12))
                    .offset(y: side * 0.025)
                    .shadow(color: .black.opacity(0.26), radius: side * 0.045, y: side * 0.045)
                metal.mask(shape)
                shape.strokeBorder(edgeReflection, lineWidth: max(1, side * 0.013))
                shape.inset(by: side * 0.048).stroke(.black.opacity(0.55), lineWidth: max(1, side * 0.012))
                metal.brightness(-0.11).mask(shape.inset(by: side * 0.065))
                shape.inset(by: side * 0.075).stroke(edgeReflection.opacity(0.7), lineWidth: 0.7)
                shape.inset(by: side * 0.11).stroke(.black.opacity(0.18), lineWidth: 0.5)
            }
        }
    }

    private var metal: some View {
        Image("award-metal").resizable().scaledToFill()
            .colorMultiply(alloy).saturation(earned ? 0.65 : 0)
            .brightness(earned ? -0.03 : -0.24)
    }

    private var edgeReflection: LinearGradient {
        LinearGradient(stops: [.init(color: .white.opacity(earned ? 0.80 : 0.30), location: 0),
            .init(color: .white.opacity(0.16), location: 0.32),
            .init(color: .black.opacity(0.65), location: 0.53),
            .init(color: .white.opacity(earned ? 0.42 : 0.16), location: 0.79),
            .init(color: .black.opacity(0.40), location: 1)], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

struct TierEmblem: View {
    var body: some View {
        ZStack {
            MachinedMedal(kind: "diamond.fill", alloy: Color(red: 0.92, green: 0.87, blue: 0.73))
            Image(systemName: "waveform.path.ecg").font(.title2.weight(.medium))
                .foregroundStyle(Color(red: 0.99, green: 0.97, blue: 0.90))
                .shadow(color: .black.opacity(0.5), radius: 1, y: 1)
        }.padding(6).accessibilityHidden(true)
    }
}
