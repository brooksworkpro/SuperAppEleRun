import SwiftUI
import Charts

struct FitnessTrendCard: View {
    @Environment(EleRunStore.self) private var store
    let action: () -> Void
    private var points: [FitnessAgePoint] {
        store.fitnessResults.map { FitnessAgePoint(id: $0.id, date: $0.date, age: FitnessScience.cardioAge(vo2max: $0.vo2max, sex: store.profile.referenceSex)) }
    }
    private var change: Double { (points.first?.age ?? 0) - (points.last?.age ?? 0) }
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Eyebrow(text: "Cardio age")
                Spacer()
                Button(action: action) {
                    Label("Results", systemImage: "arrow.up.right").font(.caption.weight(.medium))
                }.accessibilityLabel("Manage fitness results")
            }
            if points.count > 1 {
                chart.frame(height: 170)
                Text(store.fitnessProgress.detail)
                    .font(.caption).foregroundStyle(change >= 0 ? RunStyle.green : RunStyle.orange)
            } else {
                Text(store.isProfileEstimate ? "Your profile estimate is ready." : "Two fitness results start a trend.")
                    .font(.title3.weight(.semibold)).padding(.top, 12)
                Text(store.isProfileEstimate ? "A test result is optional. Profile estimates are not plotted as test results." : "You can add an existing result from a lab, fitness test or wearable.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            Text("The chart uses entered results or selected Apple Health readings. Cardio age is a comparison with study averages, not your heart’s actual age.")
                .font(.caption2).foregroundStyle(.secondary)
        }.runCard()
    }
    private var chart: some View {
        Chart {
            ForEach(points) { point in
                AreaMark(x: .value("Date", point.date), yStart: .value("Baseline", lowerBound), yEnd: .value("Estimated fitness age", point.age))
                    .foregroundStyle(LinearGradient(colors: [RunStyle.orange.opacity(0.3), .clear], startPoint: .top, endPoint: .bottom))
                LineMark(x: .value("Date", point.date), y: .value("Estimated fitness age", point.age))
                    .foregroundStyle(RunStyle.orange).lineStyle(StrokeStyle(lineWidth: 2.5))
            }
            RuleMark(y: .value("Your age", store.profile.age))
                .foregroundStyle(Color.secondary.opacity(0.5)).lineStyle(StrokeStyle(dash: [4, 4]))
        }.chartYScale(domain: lowerBound...upperBound)
            .chartXAxis { AxisMarks(values: .automatic(desiredCount: 3)) { AxisValueLabel(format: .dateTime.month(.abbreviated).day()) } }
            .chartYAxis { AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) {
                AxisGridLine(); AxisValueLabel(format: FloatingPointFormatStyle<Double>.number.precision(.fractionLength(0)))
            } }
    }
    private var lowerBound: Double { max(0, min(Double(store.profile.age), points.map(\.age).min() ?? 25) - 4) }
    private var upperBound: Double { max(Double(store.profile.age), points.map(\.age).max() ?? 75) + 4 }
    private struct FitnessAgePoint: Identifiable {
        let id: UUID
        let date: Date
        let age: Double
    }
}
