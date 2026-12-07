import SwiftUI

struct FirstRunWelcome: View {
    let start: () -> Void
    let account: () -> Void
    let close: () -> Void
    @AppStorage("firstRunSampleChosen-v1") private var sampleChosen = false
    var body: some View {
        FirstRunPage {
            VStack(alignment: .leading, spacing: 24) {
                Text("EleRun").font(.headline.bold())
                FirstRunTeaser().padding(.vertical, 12)
                FirstRunHeading(title: "Find your cardio age.", subtitle: "Two minutes of questions. Then a plan that brings it down, one easy session at a time.")
            }
        } actions: {
            VStack(spacing: 10) {
                PrimaryButton(title: "Get started", action: start)
                Button("I already use EleRun", action: account).buttonStyle(SecondaryButtonStyle())
                Button("Look around with sample data") { sampleChosen = true; close() }
                    .font(.footnote).foregroundStyle(RunStyle.secondaryText).frame(minHeight: 44)
                    .buttonStyle(.plain)
            }
        }
    }
}

private struct FirstRunTeaser: View {
    @ScaledMetric(relativeTo: .largeTitle) private var numberSize = 108.0
    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            ZStack {
                GaugeArc(start: 25, end: 75).stroke(RunStyle.elevated, style: stroke)
                GaugeArc(start: 25, end: 35).stroke(RunStyle.goal.opacity(0.45), style: stroke)
                GaugeArc(start: 35, end: 45).stroke(RunStyle.orange, style: stroke)
                    .shadow(color: RunStyle.orange.opacity(0.5), radius: 10)
                ticks(width)
                Circle().fill(RunStyle.orange).frame(width: 14, height: 14)
                    .position(GaugeGeometry.point(age: 45, width: width, radius: width * 0.4))
                Text("?").font(.system(size: numberSize * width / 350, weight: .thin))
                    .position(x: width / 2, y: width * 0.48)
                Text("Cardio age").font(.footnote.weight(.semibold)).foregroundStyle(RunStyle.secondaryText)
                    .position(x: width / 2, y: width * 0.29)
            }
        }.aspectRatio(1.25, contentMode: .fit).frame(maxWidth: 350).frame(maxWidth: .infinity)
            .accessibilityHidden(true)
    }
    private var stroke: StrokeStyle { StrokeStyle(lineWidth: 12, lineCap: .round) }
    private func ticks(_ width: CGFloat) -> some View {
        Path { path in
            for year in stride(from: 25, through: 75, by: 1) {
                let length: CGFloat = year.isMultiple(of: 5) ? 10 : 4
                path.move(to: GaugeGeometry.point(age: Double(year), width: width, radius: width * 0.4 + 10))
                path.addLine(to: GaugeGeometry.point(age: Double(year), width: width, radius: width * 0.4 + 10 + length))
            }
        }.stroke(RunStyle.tertiaryText, style: StrokeStyle(lineWidth: 1, lineCap: .round))
    }
}
