import SwiftUI
import Charts

private enum HealthSheet: String, Identifiable {
    case fitness, measurements, report
    var id: String { rawValue }
}

struct HealthView: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var sheet: HealthSheet?
    @State private var checkIn = false
    @State private var requestCheckIn = false
    private var columns: [GridItem] { Array(repeating: GridItem(.flexible(), spacing: 12), count: typeSize.isAccessibilitySize ? 1 : 2) }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    PageHeader(title: "Your health log", subtitle: "Measurements, fitness estimates and recorded activity.") { requestCheckIn = true }
                    baseline
                    metrics
                    FitnessTrendCard { sheet = .fitness }
                    HeartMinutesChart()
                    journalSummary
                    reportButton
                    PrimaryButton(title: store.currentCheckIn == nil ? "Check in this week" : "Check in again") { requestCheckIn = true }
                }.padding(20).padding(.bottom, 24)
            }.background(RunStyle.canvas(scheme)).toolbar(.hidden, for: .navigationBar)
                .sheet(item: $sheet) { sheetContent($0) }
                .sheet(isPresented: $checkIn) { CheckInEditor() }
                .modifier(CheckInPrompt(presented: $checkIn, requested: $requestCheckIn))
        }
    }
    private var baseline: some View {
        HStack(alignment: .top, spacing: 12) {
            IconBubble(symbol: store.safetyHold ? "exclamationmark.heart" : "hammer.fill")
            VStack(alignment: .leading, spacing: 8) {
                Text(store.safetyHold ? "Put your health first" : "Building your baseline").font(.title3.bold())
                Text(store.safetyHold ? "Your check-in includes warning symptoms. Pause exercise and seek medical advice. If symptoms are happening now, call emergency services." : store.state.isDemo ? "You're viewing sample trends. Make it yours on Today to start with your own data." : "Every saved workout and check-in adds to your personal picture.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
        }.runCard().overlay(RoundedRectangle(cornerRadius: 28).strokeBorder(RunStyle.orange.opacity(0.3)))
    }
    private var metrics: some View {
        LazyVGrid(columns: columns, spacing: 12) {
            metric("Cardio age", value: store.cardioAge.map(FitnessScience.ageLabel) ?? "—", unit: "yrs", color: RunStyle.orange,
                   detail: store.fitnessEstimateCaption, target: .fitness)
            metric("Resting HR", value: "\(store.latestRestingHR)", unit: "bpm", color: RunStyle.blue,
                   detail: "Latest entered reading", target: .measurements)
            metric("Blood pressure", value: store.bloodPressure, unit: "", color: RunStyle.purple,
                   detail: store.bloodPressure == "—" ? "Add a cuff reading" : "Entered reading · mmHg", target: .measurements)
            metric("Waist to height", value: String(format: "%.0f", store.profile.waistInches * 2.54 / store.profile.heightCM * 100), unit: "%", color: RunStyle.green,
                   detail: "Waist as a percentage of height", target: .measurements)
        }
    }
    private func metric(_ title: String, value: String, unit: String, color: Color, detail: String, target: HealthSheet) -> some View {
        Button { sheet = target } label: {
            VStack(alignment: .leading, spacing: 18) {
                Eyebrow(text: title).lineLimit(1).minimumScaleFactor(0.7)
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(value).font(.largeTitle.weight(.medium)).tracking(-1).minimumScaleFactor(0.6).lineLimit(1)
                    Text(unit).font(.caption).foregroundStyle(.secondary)
                }
                Rectangle().fill(LinearGradient(colors: [color.opacity(0.3), .clear], startPoint: .top, endPoint: .bottom))
                    .frame(height: 18).overlay(alignment: .top) { Capsule().fill(color).frame(height: 2) }.accessibilityHidden(true)
                Text(detail).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
            }.frame(maxWidth: .infinity, alignment: .leading).runCard()
        }.buttonStyle(.feedbackPlain)
    }
    private var journalSummary: some View {
        VStack(spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 8) {
                    Eyebrow(text: "Weight")
                    Text(store.preferences.units.weight(store.profile.weightKG)).font(.title2.weight(.semibold))
                }
                Spacer()
                IconBubble(symbol: "scalemass", color: .gray)
            }.runCard()
            HStack {
                VStack(alignment: .leading, spacing: 8) {
                    Eyebrow(text: "How you've felt")
                    Text(store.currentCheckIn?.overall.map { "\($0) / 5" } ?? "Your next check-in").font(.title2.weight(.semibold))
                }
                Spacer()
                Image(systemName: "heart.text.clipboard").foregroundStyle(RunStyle.orange)
            }.runCard()
        }
    }
    private var reportButton: some View {
        Button { sheet = .report } label: {
            HStack(spacing: 12) {
                IconBubble(symbol: "doc.text")
                VStack(alignment: .leading, spacing: 4) {
                    Text("Your \(Date().formatted(.dateTime.month(.wide))) report").font(.headline)
                    Text("A little perspective on your progress.").font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
            }.runCard()
        }.buttonStyle(.feedbackPlain)
    }
    @ViewBuilder private func sheetContent(_ target: HealthSheet) -> some View {
        switch target {
        case .fitness: FitnessView()
        case .measurements: NavigationStack { MeasurementsView() }
        case .report: MonthlyReportView()
        }
    }
}

struct HeartMinutesChart: View {
    @Environment(EleRunStore.self) private var store
    private var weeks: [WeekTotal] {
        (0..<12).compactMap { offset in
            guard let start = Calendar.current.date(byAdding: .weekOfYear, value: offset - 11, to: store.weekInterval.start),
                  let end = Calendar.current.date(byAdding: .weekOfYear, value: 1, to: start) else { return nil }
            let total = store.workouts.filter { $0.date >= start && $0.date < end }.reduce(0) { $0 + $1.heartMinutes }
            return WeekTotal(date: start, total: total)
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Eyebrow(text: "Activity minutes · 12 weeks")
            chart.frame(height: 150)
            Text("WHO recommends 150–300 moderate or 75–150 vigorous minutes per week. Your reported vigorous minutes count double here.")
                .font(.caption).foregroundStyle(.secondary)
        }.runCard()
    }
    private var chart: some View {
        Chart {
            if let start = weeks.first?.date, let end = Calendar.current.date(byAdding: .weekOfYear, value: 1, to: weeks.last?.date ?? Date()) {
                RectangleMark(xStart: .value("Start", start), xEnd: .value("End", end), yStart: .value("Lower target", 150), yEnd: .value("Upper target", 300))
                    .foregroundStyle(RunStyle.green.opacity(0.15))
            }
            ForEach(weeks) { week in
                BarMark(x: .value("Week", week.date, unit: .weekOfYear), y: .value("Activity minutes", week.total))
                    .foregroundStyle(RunStyle.orange).cornerRadius(4)
            }
        }.chartYScale(domain: 0...max(310, (weeks.map(\.total).max() ?? 0) + 20))
            .chartXAxis { AxisMarks(values: .automatic(desiredCount: 3)) { AxisValueLabel(format: .dateTime.month(.abbreviated).day()) } }
            .chartYAxis { AxisMarks(position: .trailing, values: [0, 150, 300]) { AxisGridLine(); AxisValueLabel() } }
            .accessibilityLabel("Weekly activity minutes. Shading shows the WHO adult guideline of 150 to 300 moderate minutes. Reported vigorous minutes count twice.")
    }
    private struct WeekTotal: Identifiable {
        var id: Date { date }
        let date: Date
        let total: Double
    }
}

struct MonthlyReportView: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    private var runs: [WorkoutRecord] {
        guard let month = Calendar.current.dateInterval(of: .month, for: Date()) else { return [] }
        return store.workouts.filter { month.contains($0.date) }
    }
    private var distanceKM: Double? {
        let distances = runs.compactMap(\.completedDistanceKM)
        return distances.isEmpty ? nil : distances.reduce(0, +)
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    Text("Your monthly activity").font(.largeTitle.bold())
                    Text(store.state.isDemo ? "Sample journey · this month's summary" : "Your logged activity this month").font(.subheadline).foregroundStyle(.secondary)
                    MetricTile(title: "Sessions", value: "\(runs.count)", unit: "times you showed up").runCard()
                    MetricTile(title: "Activity minutes", value: "\(Int(runs.reduce(0) { $0 + $1.heartMinutes }))", unit: "moderate + twice vigorous minutes").runCard()
                    MetricTile(title: "Distance", value: store.preferences.units.completedDistance(distanceKM), unit: "GPS and entered distances").runCard()
                    Text("Keep the habit manageable. Make room for recovery, and use your weekly check-in to notice how you feel. These are activity totals, not a diagnosis of heart health.").font(.subheadline).foregroundStyle(.secondary)
                }.padding(24)
            }.background(RunStyle.canvas(scheme)).navigationTitle(Date().formatted(.dateTime.month(.wide)))
                .navigationBarTitleDisplayMode(.inline).toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}
