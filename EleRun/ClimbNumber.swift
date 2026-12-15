import CoreText
import SwiftUI

/// The big number behind the peak. It counts while its value animates, in the result reveals.
struct ClimbNumber: View, Animatable {
    /// Nil shows a question mark.
    nonisolated var value: Double?
    let time: ClimbTime
    /// Screen width over 402.
    let scale: CGFloat

    nonisolated init(value: Double?, time: ClimbTime, scale: CGFloat) {
        self.value = value
        self.time = time
        self.scale = scale
    }
    nonisolated var animatableData: Double {
        get { value ?? 0 }
        set { if value != nil { value = newValue } }
    }

    var body: some View {
        let number = ClimbTrail.shared.number, tone = number.tone(time)
        let glyphs = ClimbGlyphs(value.map(FitnessScience.ageLabel) ?? "?")
        // The colors run over the digits and a little room above and below them.
        let room = (glyphs.bottom - glyphs.top) * 0.1875
        let height = ClimbTrail.shared.space[1]
        glyphs
            .fill(LinearGradient(stops: zip(tone.colors, tone.stops).map { Gradient.Stop(color: Color(hexString: $0), location: $1) },
                                 startPoint: UnitPoint(x: 0.5, y: (glyphs.top - room) / height),
                                 endPoint: UnitPoint(x: 0.5, y: (glyphs.bottom + room) / height)))
            .frame(width: ClimbTrail.shared.space[0] * scale, height: height * scale)
            .shadow(color: Color(hexString: tone.glow).opacity(tone.glowOpacity), radius: number.glowRadius * scale)
            .accessibilityHidden(true)
    }
}

/// The digits as outlines, so their place and height are exact: 156 tall from y 181 to y 337,
/// centered on the summit. The question mark leaves its dot to the summit.
private struct ClimbGlyphs: Shape {
    let top: CGFloat
    let bottom: CGFloat
    private let outline: Path

    init(_ text: String) {
        let number = ClimbTrail.shared.number
        let height = number.bottom - number.top
        let base = UIFont.monospacedDigitSystemFont(ofSize: 220, weight: .bold)
        let font = base.withSize(220 * height / base.capHeight)
        let path = CGMutablePath()
        var x = 0.0
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: font]))
        for run in CTLineGetGlyphRuns(line) as? [CTRun] ?? [] {
            let count = CTRunGetGlyphCount(run)
            var glyphs = [CGGlyph](repeating: 0, count: count), advances = [CGSize](repeating: .zero, count: count)
            CTRunGetGlyphs(run, CFRange(), &glyphs)
            CTRunGetAdvances(run, CFRange(), &advances)
            for (glyph, advance) in zip(glyphs, advances) {
                if let letter = CTFontCreatePathForGlyph(font, glyph, nil) {
                    path.addPath(letter, transform: CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: x, ty: 0))
                }
                x += advance.width - 8
            }
        }
        x += 8
        if text == "?", let mark = path.componentsSeparated().min(by: { $0.boundingBox.minY < $1.boundingBox.minY }),
           let dot = path.componentsSeparated().max(by: { $0.boundingBox.minY < $1.boundingBox.minY }) {
            var place = CGAffineTransform(translationX: number.centerX - dot.boundingBox.midX, y: number.bottom)
            outline = Path(mark.copy(using: &place) ?? mark)
            (top, bottom) = (number.top, number.bottom)
            return
        }
        // "≤25" and "75+" shrink to fit and end a little higher, so the middle digit stays readable.
        let long = text.count > 2
        let shrink = long ? min(1, number.threeCharacterWidth / max(1, path.boundingBox.width)) : 1
        bottom = long ? number.threeCharacterBottom : number.bottom
        top = bottom - height * shrink
        var place = CGAffineTransform(translationX: number.centerX - x * shrink / 2, y: bottom).scaledBy(x: shrink, y: shrink)
        outline = Path(path.copy(using: &place) ?? path)
    }

    func path(in rect: CGRect) -> Path {
        let scale = rect.width / ClimbTrail.shared.space[0]
        return outline.applying(CGAffineTransform(scaleX: scale, y: scale))
    }
}

extension Color {
    /// "#FF6B2C", as in climb-trail.json.
    init(hexString: String) {
        self.init(hex: UInt32(hexString.dropFirst(), radix: 16) ?? 0xFFFFFF)
    }
}
