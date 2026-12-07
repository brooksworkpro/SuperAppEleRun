import SwiftUI

/// Vector geometry and paint from Branding/EleRun-mark.svg, including its viewBox.
/// The letter and dot are independent so the launch can animate them separately.
struct SprintMark: View {
    let height: CGFloat
    var letterOffset: CGFloat = 0
    var letterOpacity: Double = 1
    var dotScale: CGFloat = 1
    var dotOpacity: Double = 1

    var body: some View {
        let scale = height / 612
        ZStack(alignment: .topLeading) {
            SprintLetterShape().fill(SprintMarkGeometry.gradient)
                .offset(x: letterOffset).opacity(letterOpacity)
            Circle().fill(Color(red: 43 / 255, green: 217 / 255, blue: 198 / 255))
                .frame(width: 116 * scale, height: 116 * scale)
                .scaleEffect(dotScale).opacity(dotOpacity)
                .position(x: (839.3 - 150) * scale, y: (282 - 196) * scale)
        }
        .frame(width: 770 * scale, height: height)
        .accessibilityHidden(true).allowsHitTesting(false)
    }
}

private struct SprintLetterShape: Shape {
    func path(in rect: CGRect) -> Path {
        var letter = Path()
        letter.move(to: CGPoint(x: 240, y: 250))
        letter.addLine(to: CGPoint(x: 548, y: 250))
        letter.addArc(center: CGPoint(x: 548, y: 410), radius: 160,
                      startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: false)
        letter.addLine(to: CGPoint(x: 240, y: 570))
        letter.addLine(to: CGPoint(x: 240, y: 470))
        letter.addLine(to: CGPoint(x: 548, y: 470))
        letter.addArc(center: CGPoint(x: 548, y: 410), radius: 60,
                      startAngle: .degrees(90), endAngle: .degrees(-90), clockwise: true)
        letter.addLine(to: CGPoint(x: 240, y: 350))
        letter.closeSubpath()
        letter.addRect(CGRect(x: 240, y: 690, width: 262, height: 100))

        // Match the SVG's 1-unit outline without Boolean operations on
        // coincident fill/stroke edges. All contours use nonzero winding.
        let outline = letter.strokedPath(StrokeStyle(lineWidth: 1))
        letter.addPath(outline)
        letter.addPath(clippedLeg)
        return letter.applying(SprintMarkGeometry.transform(in: rect))
    }

    private var clippedLeg: Path {
        // Exact outline of M566 532 L702 690 L684 812, with a 118-unit
        // round join and butt caps, intersected with the SVG's y=540…790 clip.
        // Explicit contours avoid platform-dependent stroke Boolean results.
        var leg = Path()
        leg.move(to: CGPoint(x: 556.7058823529411, y: 540))
        leg.addLine(to: CGPoint(x: 650.7327004079332, y: 540))
        leg.addLine(to: CGPoint(x: 746.7161328344142, y: 651.5101641425296))
        leg.addArc(center: CGPoint(x: 702, y: 690), radius: 59,
                   startAngle: .degrees(-40.72053646975478),
                   endAngle: .degrees(8.3929251873925), clockwise: false)
        leg.addLine(to: CGPoint(x: 746.8846105284335, y: 790))
        leg.addLine(to: CGPoint(x: 627.607192750255, y: 790))
        leg.addLine(to: CGPoint(x: 639.6969922901867, y: 708.0580253404627))
        leg.addLine(to: CGPoint(x: 521.2838671655858, y: 570.4898358574704))
        leg.closeSubpath()
        return leg
    }
}

private enum SprintMarkGeometry {
    static let lean = -tan(CGFloat(14) * .pi / 180)

    static func transform(in rect: CGRect) -> CGAffineTransform {
        let scale = min(rect.width / 770, rect.height / 612)
        let x = rect.minX + (rect.width - 770 * scale) / 2
        let y = rect.minY + (rect.height - 612 * scale) / 2
        return CGAffineTransform(a: scale, b: 0, c: lean * scale, d: scale,
                                 tx: x + (-150 - lean * 512) * scale, ty: y - 196 * scale)
    }

    static var gradient: LinearGradient {
        // Preserve the SVG's user-space gradient under the skew. The gradient
        // normal uses the inverse transpose, rather than skewing its endpoints.
        let start = CGPoint(x: 250 + lean * (230 - 512), y: 230)
        let dx: CGFloat = 550
        let dy = 570 - lean * dx
        let length = (550 * 550 + 570 * 570) / (dx * dx + dy * dy)
        let end = CGPoint(x: start.x + dx * length, y: start.y + dy * length)
        return LinearGradient(stops: [
            .init(color: Color(red: 1, green: 162 / 255, blue: 94 / 255), location: 0),
            .init(color: Color(red: 1, green: 107 / 255, blue: 44 / 255), location: 0.5),
            .init(color: Color(red: 228 / 255, green: 65 / 255, blue: 12 / 255), location: 1)
        ], startPoint: unit(start), endPoint: unit(end))
    }

    private static func unit(_ point: CGPoint) -> UnitPoint {
        UnitPoint(x: (point.x - 150) / 770, y: (point.y - 196) / 612)
    }
}
