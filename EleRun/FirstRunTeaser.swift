import SwiftUI

/// An illustrative 4.8-second cycle, with no stored reading or running work offscreen.
struct FirstRunTeaser: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var visible = false
    @State private var start = Date.now
    @ScaledMetric(relativeTo: .largeTitle) private var numberSize = 108.0
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion || !visible || scenePhase != .active)) { context in
            let elapsed = reduceMotion ? 3.3 : max(0, context.date.timeIntervalSince(start)).truncatingRemainder(dividingBy: 4.8)
            GeometryReader { geometry in dial(width: geometry.size.width, time: elapsed) }
        }
        .aspectRatio(1.25, contentMode: .fit).frame(maxWidth: 350).frame(maxWidth: .infinity)
        .accessibilityHidden(true)
        .onAppear { visible = true }
        .onDisappear { visible = false }
    }
    private func ease(_ value: Double) -> Double {
        let clamped = min(1, max(0, value))
        return 1 - pow(1 - clamped, 3)
    }
    private func dial(width: CGFloat, time: Double) -> some View {
        let goal = ease(time / 0.85)
        let sweep = ease((time - 0.85) / 1.35)
        let marker = 36 + 5 * sweep
        let pulse = ease((time - 2.2) / 0.9)
        let landed = time >= 2.2
        let visibility = min(1, time / 0.2) * (1 - ease((time - 4.15) / 0.65))
        return ZStack {
            GaugeArc(start: 25, end: 75).stroke(RunStyle.elevated, style: stroke)
            GaugeArc(start: 25, end: 25 + 11 * goal).stroke(RunStyle.goal.opacity(0.45), style: stroke)
                .opacity(visibility)
            GaugeArc(start: 36, end: marker).stroke(RunStyle.orange, style: stroke)
                .shadow(color: RunStyle.orange.opacity(0.4), radius: 8).opacity(visibility)
            ticks(width)
            markerView(width: width, age: marker, pulse: pulse, landed: landed).opacity(visibility)
            Text("?").font(.system(size: min(numberSize, 136) * width / 350, weight: .thin))
                .opacity(0.55 + 0.45 * sweep * visibility)
                .position(x: width / 2, y: width * 0.48)
            Text("Cardio age").font(.footnote.weight(.semibold)).foregroundStyle(RunStyle.secondaryText)
                .position(x: width / 2, y: width * 0.29)
        }
    }
    private func markerView(width: CGFloat, age: Double, pulse: Double, landed: Bool) -> some View {
        ZStack {
            Circle().stroke(RunStyle.orange, lineWidth: 1.5)
                .frame(width: 14 + 48 * pulse, height: 14 + 48 * pulse)
                .opacity(landed && !reduceMotion ? 0.65 * (1 - pulse) : 0)
            Circle().fill(RunStyle.orange).frame(width: 14, height: 14)
                .scaleEffect(landed && !reduceMotion ? 1 + 0.25 * sin(pulse * .pi) : 1)
        }.position(GaugeGeometry.point(age: age, width: width))
    }
    private var stroke: StrokeStyle { StrokeStyle(lineWidth: 12, lineCap: .round) }
    private func ticks(_ width: CGFloat) -> some View {
        Path { path in
            for year in 25...75 {
                let length: CGFloat = year.isMultiple(of: 5) ? 10 : 4
                path.move(to: GaugeGeometry.point(age: Double(year), width: width, radius: width * 0.4 + 10))
                path.addLine(to: GaugeGeometry.point(age: Double(year), width: width, radius: width * 0.4 + 10 + length))
            }
        }.stroke(RunStyle.tertiaryText, style: StrokeStyle(lineWidth: 1, lineCap: .round))
    }
}
