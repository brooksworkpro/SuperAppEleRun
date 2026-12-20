import SwiftUI

/// Current pace is solid and the prior repeat is dashed. Higher is faster.
/// The top and bottom of the shared scale leave room for GPS noise.
struct PaceTraceView: View {
    let trace: PaceTrace
    let units: RunUnits
    var replay = false
    private var color: Color { RunStyle.phaseText(trace.phase.resolvedKind) }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.x8) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Space.x12) {
                    currentLabel.fixedSize()
                    Spacer(minLength: 0)
                    referenceLabel.fixedSize()
                }
                VStack(alignment: .leading, spacing: Space.x4) {
                    currentLabel
                    referenceLabel
                }
            }.font(RunType.footnote).monospacedDigit()
            plot.frame(height: replay ? 62 : 46)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Pace over 15 seconds")
        .accessibilityValue(voiceOver)
        .accessibilityIdentifier(replay ? "workout.replay.pace" : "workout.live.pace")
    }

    private var currentLabel: some View {
        HStack(spacing: Space.x4) {
            Capsule().fill(color).frame(width: 14, height: 3)
            Text(replay ? formatted(trace.speed) : "15s pace")
                .foregroundStyle(color)
        }
    }

    @ViewBuilder private var referenceLabel: some View {
        if let reference = trace.reference {
            HStack(spacing: Space.x4) {
                HStack(spacing: 2) {
                    Capsule().frame(width: 6, height: 2)
                    Capsule().frame(width: 6, height: 2)
                }
                Text("\(trace.previousLabel) · \(formatted(reference))")
            }.foregroundStyle(RunStyle.secondaryText)
        } else {
            Text("Last \(trace.current.count - 1) sec").foregroundStyle(RunStyle.secondaryText)
        }
    }

    private func formatted(_ speed: Double) -> String {
        units.pace(seconds: 1000 / speed, kilometers: 1)
    }

    private var voiceOver: String {
        func pace(_ speed: Double) -> String {
            let time = Duration.seconds((units.metersPerDistance / speed).rounded())
                .formatted(.units(allowed: [.minutes, .seconds], width: .wide))
            return "\(time) per \(units == .metric ? "kilometer" : "mile")"
        }
        var text = pace(trace.speed)
        if let reference = trace.reference {
            text += ". \(trace.previousLabel) at this point, \(pace(reference))"
        }
        return text
    }

    private var plot: some View {
        let accent = color
        let muted = RunStyle.secondaryText
        let values = (trace.current + trace.previous).compactMap { $0 }
        let lowest = values.min() ?? trace.speed
        let highest = values.max() ?? trace.speed
        let middle = (lowest + highest) / 2
        let span = max(highest - lowest, middle * 0.15)
        return Canvas { context, size in
            let width = max(0, size.width - 16)
            let height = max(0, size.height - 16)
            var grid = Path()
            for tick in 0...4 {
                let x = 8 + width * Double(tick) / 4
                grid.move(to: CGPoint(x: x, y: 0))
                grid.addLine(to: CGPoint(x: x, y: size.height))
            }
            context.stroke(grid, with: .color(muted.opacity(0.35)),
                           style: StrokeStyle(lineWidth: 0.8, dash: [2, 4]))

            func draw(_ samples: [Double?], prior: Bool) {
                var path = Path()
                var last: CGPoint?
                for (index, speed) in samples.enumerated() {
                    guard let speed else { last = nil; continue }
                    let x = 8 + width * Double(index) / Double(max(1, samples.count - 1))
                    let y = 8 + height * (0.5 - (speed - middle) / span)
                    let point = CGPoint(x: x, y: y)
                    if last == nil { path.move(to: point) } else { path.addLine(to: point) }
                    last = point
                }
                guard let last else { return }
                let ink = prior ? muted : accent
                if !prior {
                    context.stroke(path, with: .color(ink.opacity(0.12)),
                                   style: StrokeStyle(lineWidth: 9, lineCap: .round, lineJoin: .round))
                    context.fill(Path(ellipseIn: CGRect(x: last.x - 8, y: last.y - 8, width: 16, height: 16)),
                                 with: .color(ink.opacity(0.22)))
                }
                context.stroke(path, with: .color(ink),
                               style: StrokeStyle(lineWidth: prior ? 1.8 : 3, lineCap: .round,
                                                  lineJoin: .round, dash: prior ? [4, 5] : []))
                let radius = prior ? 2.5 : 4.0
                let end = CGRect(x: last.x - radius, y: last.y - radius, width: radius * 2, height: radius * 2)
                context.fill(Path(ellipseIn: end), with: .color(ink))
            }
            draw(trace.previous, prior: true)
            draw(trace.current, prior: false)
        }
    }
}
