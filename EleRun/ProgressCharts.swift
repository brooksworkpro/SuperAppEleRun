import SwiftUI
import Charts

struct ProgressAgeChart: View {
    @Environment(EleRunStore.self) private var store
    private var points: [FitnessAgePoint] {
        store.fitnessResults.map { FitnessAgePoint(id: $0.id, date: $0.date, age: FitnessScience.cardioAge(vo2max: $0.vo2max, sex: store.profile.referenceSex)) }
    }
    private var lowerBound: Double { max(0, min(Double(store.profile.age), points.map(\.age).min() ?? 25) - 4) }
    private var upperBound: Double { max(Double(store.profile.age), points.map(\.age).max() ?? 75) + 4 }
    private var start: Date { min(points.first?.date ?? store.currentDate, Calendar.current.date(byAdding: .weekOfYear, value: -12, to: store.currentDate) ?? store.currentDate) }
    private var next: Date { Calendar.current.date(byAdding: .weekOfYear, value: 5, to: points.last?.date ?? store.currentDate) ?? store.currentDate }
    private var estimate: Double? { store.profileVO2Estimate.map { FitnessScience.cardioAge(vo2max: $0, sex: store.profile.referenceSex) } }
    private var monthTicks: [Date] {
        let calendar = Calendar.current
        let first = calendar.dateInterval(of: .month, for: start)?.start ?? start
        let count = max(1, calendar.dateComponents([.month], from: first, to: next).month ?? 1)
        let dates = stride(from: 1, through: count, by: max(1, count / 3)).compactMap { calendar.date(byAdding: .month, value: $0, to: first) }
        return Array(dates.filter { $0 < next.addingTimeInterval(-10 * 86400) }.prefix(3)) + [next]
    }

    var body: some View {
        Chart {
            goalBand
            if let estimate {
                RuleMark(xStart: .value("Start", start), xEnd: .value("First result", points.first?.date ?? .now), y: .value("Profile estimate", estimate))
                    .foregroundStyle(RunStyle.orange.opacity(0.55)).lineStyle(StrokeStyle(lineWidth: 2, dash: [5, 4]))
            }
            ForEach(points) { point in
                LineMark(x: .value("Date", point.date), y: .value("Cardio age", point.age), series: .value("Series", "Measured"))
                    .foregroundStyle(RunStyle.orange).lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                PointMark(x: .value("Date", point.date), y: .value("Cardio age", point.age))
                    .foregroundStyle(RunStyle.orange).symbolSize(point.id == points.last?.id ? 65 : 30)
            }
            latestAndNext
        }.chartXScale(domain: start...next).chartYScale(domain: lowerBound...upperBound)
            .chartXAxis { AxisMarks(preset: .aligned, values: monthTicks) { value in
                AxisValueLabel(anchor: value.index == monthTicks.count - 1 ? .topTrailing : .top, collisionResolution: .disabled) {
                    if let date = value.as(Date.self) {
                        Text(abs(date.timeIntervalSince(next)) < 1 ? "Next" : date.formatted(.dateTime.month(.abbreviated)))
                            .foregroundStyle(RunStyle.secondaryText)
                    }
                }
            } }
            .chartYAxis { AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) {
                AxisGridLine().foregroundStyle(RunStyle.border)
                AxisValueLabel(format: FloatingPointFormatStyle<Double>.number.precision(.fractionLength(0)))
                    .foregroundStyle(RunStyle.secondaryText)
            } }
            .frame(height: 210).padding(.top, 8)
            .accessibilityRepresentation { Text(accessibilitySummary) }
    }
    @ChartContentBuilder private var goalBand: some ChartContent {
        RectangleMark(xStart: .value("Start", start), xEnd: .value("End", next),
                      yStart: .value("Lower", lowerBound), yEnd: .value("Your age", Double(store.profile.age)))
            .foregroundStyle(RunStyle.goal.opacity(0.10))
        RuleMark(y: .value("Your age", store.profile.age)).foregroundStyle(RunStyle.goal.opacity(0.7))
            .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
            .annotation(position: .top, alignment: .leading) {
                Text("Your age · \(store.profile.age)").font(.caption2.weight(.medium)).foregroundStyle(RunStyle.positiveText)
            }
    }
    @ChartContentBuilder private var latestAndNext: some ChartContent {
        if let latest = points.last {
            RuleMark(xStart: .value("Latest", latest.date), xEnd: .value("Next check", next), y: .value("No prediction", latest.age))
                .foregroundStyle(RunStyle.secondaryText.opacity(0.5)).lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 4]))
            PointMark(x: .value("Latest date", latest.date), y: .value("Latest age", latest.age))
                .symbol { Circle().stroke(RunStyle.orange.opacity(0.4), lineWidth: 4).frame(width: 16, height: 16)
                    .shadow(color: RunStyle.orange.opacity(0.6), radius: 7) }
                .annotation(position: .top) { Text(FitnessScience.ageLabel(latest.age)).font(RunType.caption).foregroundStyle(RunStyle.accentText) }
            PointMark(x: .value("Next check", next), y: .value("Unknown age", latest.age))
                .symbol {
                    Text("?").font(.caption.weight(.semibold)).foregroundStyle(RunStyle.secondaryText)
                        .frame(width: 23, height: 23).background(RunStyle.surface, in: Circle())
                        .overlay(Circle().stroke(RunStyle.secondaryText, style: StrokeStyle(lineWidth: 1, dash: [3, 3])))
                }
        }
    }
    private var accessibilitySummary: String {
        let latest = points.last.map { "latest cardio age \(FitnessScience.ageLabel($0.age)) on \($0.date.formatted(date: .abbreviated, time: .omitted))" }
        let fallback = estimate.map { "profile estimate \(FitnessScience.ageLabel($0))" } ?? "no estimate or measured results"
        return "Cardio age trend, \(points.count) measured results, \(latest ?? fallback), goal zone your age \(store.profile.age) and under, next check \(next.formatted(date: .abbreviated, time: .omitted)), no prediction."
    }
    private struct FitnessAgePoint: Identifiable { let id: UUID; let date: Date; let age: Double }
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
    private var maximum: Double { max(200, (weeks.map(\.total).max() ?? 0) + 20) }
    private var current: Int { Int(weeks.last?.total ?? 0) }
    var body: some View {
        VStack(alignment: .leading, spacing: Space.x16) {
            Text("Activity").font(RunType.headline)
            (Text("\(current)").foregroundColor(RunStyle.accentText) + Text(" of 150 min this week").foregroundColor(RunStyle.secondaryText))
                .font(RunType.footnote)
            chart
            HStack(spacing: Space.x16) {
                legend("150+ minutes", color: RunStyle.goal)
                legend("Under 150", color: RunStyle.orange)
            }
            Text("Moderate minutes count once, vigorous minutes twice.").font(RunType.caption).foregroundStyle(RunStyle.secondaryText)
        }.emberCard()
    }
    private var chart: some View {
        VStack(spacing: Space.x8) {
            GeometryReader { geometry in
                let height = geometry.size.height
                let goalY = height * (1 - 150 / maximum)
                HStack(alignment: .bottom, spacing: 8) {
                    ForEach(Array(weeks.enumerated()), id: \.element.id) { index, week in
                        bar(week, current: index == 11, height: height)
                    }
                }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                ProgressDash().stroke(RunStyle.goal.opacity(0.7), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    .frame(height: 1).offset(y: goalY)
                Text("150").font(.caption2.weight(.medium)).foregroundStyle(RunStyle.positiveText)
                    .padding(.horizontal, 3).background(RunStyle.surface).position(x: geometry.size.width - 10, y: goalY - 10)
            }.frame(height: 170)
            HStack {
                ForEach([0, 4, 8, 11], id: \.self) { index in
                    if index > 0 { Spacer(minLength: 0) }
                    Text(index == 11 ? "This week" : (weeks.indices.contains(index) ? weeks[index].date.formatted(.dateTime.month(.abbreviated).day()) : ""))
                        .font(.caption2).foregroundStyle(RunStyle.secondaryText)
                }
            }
        }.accessibilityRepresentation {
            Text("Weekly activity, \(weeks.filter { $0.total >= 150 }.count) of the last 12 weeks reached 150 minutes, this week \(current) minutes.")
        }
    }
    private func bar(_ week: WeekTotal, current: Bool, height: CGFloat) -> some View {
        let met = week.total >= 150
        let color = met ? RunStyle.goal : RunStyle.orange
        let barHeight = week.total > 0 ? max(3, height * week.total / maximum) : 3
        return RoundedRectangle(cornerRadius: 4)
            .fill(week.total == 0 ? RunStyle.graphite : color.opacity(current && !met ? 0.45 : 1))
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(current && !met && week.total > 0 ? RunStyle.accentText : .clear, lineWidth: 1))
            .frame(maxWidth: .infinity).frame(height: barHeight)
            .shadow(color: met ? RunStyle.goal.opacity(0.3) : .clear, radius: 7)
    }
    private func legend(_ title: String, color: Color) -> some View {
        HStack(spacing: 6) { Circle().fill(color).frame(width: 6, height: 6); Text(title).font(RunType.caption).foregroundStyle(RunStyle.secondaryText) }
    }
    private struct WeekTotal: Identifiable { var id: Date { date }; let date: Date; let total: Double }
}
