import SwiftUI
import Charts

/// A display of saved GPS altitude only; never changes the recorded ascent or terrain effort.
struct WorkoutElevationChart: View {
    let units: RunUnits
    private let samples: [Sample]
    private let ascent: Double?
    private let descent: Double?

    init(capture: WorkoutCapture, units: RunUnits) {
        self.units = units
        let elevation = WorkoutElevation(capture: capture, forDisplay: true)
        ascent = elevation.ascent
        descent = elevation.descent
        var result: [Sample] = []
        var previous: RoutePoint?
        var series = 0
        for point in capture.points {
            guard let altitude = point.altitude, altitude.isFinite,
                  point.elapsed.isFinite, point.elapsed >= 0,
                  point.verticalAccuracy.map({ $0.isFinite && (0...10).contains($0) }) ?? true else {
                previous = nil
                series += 1
                continue
            }
            if let previous, previous.segment != point.segment || point.date <= previous.date
                || point.date.timeIntervalSince(previous.date) > 15 || point.elapsed <= previous.elapsed {
                series += 1
            }
            result.append(Sample(id: point.id, minutes: point.elapsed / 60,
                                 altitude: altitude * (units == .imperial ? 3.280839895 : 1), series: series))
            previous = point
        }
        samples = result
    }

    var body: some View {
        if samples.count > 1 {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("Elevation").font(RunType.headline)
                    Spacer()
                }
                AdaptiveRow(spacing: 16) {
                    if let ascent { Text("↑ \(units.elevation(ascent))") }
                    if let descent { Text("↓ \(units.elevation(descent))") }
                }.font(RunType.subheadline).monospacedDigit()
                chart.frame(height: 240).dynamicTypeSize(...DynamicTypeSize.xLarge)
                AdaptiveRow {
                    Text("Min \(Int(minimum.rounded())) \(symbol)")
                    Spacer(minLength: 0)
                    Text("Max \(Int(maximum.rounded())) \(symbol)")
                }.font(.caption).monospacedDigit().foregroundStyle(.secondary)
            }.emberCard()
        }
    }

    private var symbol: String { units == .imperial ? "ft" : "m" }
    private var minimum: Double { samples.map(\.altitude).min() ?? 0 }
    private var maximum: Double { samples.map(\.altitude).max() ?? 0 }
    private var domain: ClosedRange<Double> {
        let padding = max(1, (maximum - minimum) * 0.08)
        return (minimum - padding)...(maximum + padding)
    }
    private var chart: some View {
        Chart(samples) { sample in
            AreaMark(x: .value("Active minutes", sample.minutes),
                     yStart: .value("Baseline", domain.lowerBound),
                     yEnd: .value("Elevation", sample.altitude),
                     series: .value("GPS segment", sample.series))
                .foregroundStyle(LinearGradient(colors: [RunStyle.primaryText.opacity(0.28), RunStyle.primaryText.opacity(0.02)],
                                                startPoint: .top, endPoint: .bottom))
            LineMark(x: .value("Active minutes", sample.minutes), y: .value("Elevation", sample.altitude),
                     series: .value("GPS segment", sample.series))
                .foregroundStyle(RunStyle.primaryText).lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        }
        .chartYScale(domain: domain).chartLegend(.hidden)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 3)) {
                AxisValueLabel(format: FloatingPointFormatStyle<Double>.number.precision(.fractionLength(0)))
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: [minimum, maximum]) {
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                    .foregroundStyle(Color.secondary.opacity(0.2))
            }
        }
        .chartXAxisLabel("Active minutes", alignment: .trailing)
        .accessibilityLabel("Recorded GPS elevation in \(symbol). Gaps stay unconnected.")
        .accessibilityIdentifier("workout.elevationChart")
    }

    private struct Sample: Identifiable {
        let id: Date
        let minutes: Double
        let altitude: Double
        let series: Int
    }
}
