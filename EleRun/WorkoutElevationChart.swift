import SwiftUI
import Charts

/// A display of saved GPS altitude only; never changes the recorded ascent or terrain effort.
struct WorkoutElevationChart: View {
    let units: RunUnits
    private let samples: [Sample]
    private let ascent: Double?

    init(capture: WorkoutCapture, units: RunUnits) {
        self.units = units
        ascent = WorkoutElevation(capture: capture).ascent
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
            Section {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Eyebrow(text: "Elevation")
                        Spacer()
                        if let ascent { Text("↑ \(units.elevation(ascent))").font(.subheadline.weight(.semibold)).monospacedDigit() }
                    }
                    chart.frame(height: 210)
                    HStack {
                        Text("Min \(Int(minimum.rounded())) \(symbol)")
                        Spacer()
                        Text("Max \(Int(maximum.rounded())) \(symbol)")
                    }.font(.caption).monospacedDigit().foregroundStyle(.secondary)
                }.padding(.vertical, 8)
            }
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
                     series: .value("GPS segment", sample.series), stacking: .unstacked)
                .foregroundStyle(LinearGradient(colors: [RunStyle.orange.opacity(0.28), RunStyle.orange.opacity(0.02)],
                                                startPoint: .top, endPoint: .bottom))
            LineMark(x: .value("Active minutes", sample.minutes), y: .value("Elevation", sample.altitude),
                     series: .value("GPS segment", sample.series))
                .foregroundStyle(RunStyle.orange).lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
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
                AxisValueLabel(format: FloatingPointFormatStyle<Double>.number.precision(.fractionLength(0)))
            }
        }
        .chartXAxisLabel("Active minutes", alignment: .trailing)
        .accessibilityLabel("Recorded GPS elevation in \(symbol). Gaps stay unconnected.")
        .accessibilityIdentifier("workout.elevationChart")
    }

    private struct Sample: Identifiable {
        let id: UUID
        let minutes: Double
        let altitude: Double
        let series: Int
    }
}
