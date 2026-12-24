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
        }
            // The next check's “?” stays inside the graph, clear of the ages beside it.
            .chartXScale(domain: start...next, range: .plotDimension(startPadding: 0, endPadding: 14))
            .chartYScale(domain: lowerBound...upperBound)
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
            .dynamicTypeSize(...DynamicTypeSize.xLarge) // Larger labels would cover each other.
            .accessibilityRepresentation { Text(accessibilitySummary) }
    }
    @ChartContentBuilder private var goalBand: some ChartContent {
        RectangleMark(yStart: .value("Lower", lowerBound), yEnd: .value("Your age", Double(store.profile.age)))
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
    var body: some View {
        ActivityHistoryCard(weeks: ActivityWeek.history(store.state.workouts, now: store.currentDate))
    }
}

struct ActivityHistoryCard: View {
    let weeks: [ActivityWeek]
    @State private var selected: Date?
    @State private var expanded = false
    @State private var workout: WorkoutRecord?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    private var maximum: Double { max(200, (weeks.map(\.minutes).max() ?? 0) + 20) }
    private var last: Int { weeks.count - 1 }
    private var index: Int { weeks.firstIndex { $0.id == selected } ?? last }

    var body: some View {
        if weeks.indices.contains(index) {
            let week = weeks[index]
            VStack(alignment: .leading, spacing: Space.x12) {
                AdaptiveRow {
                    Text("Activity").font(RunType.headline)
                    Spacer(minLength: Space.x8)
                    if index != last {
                        Button { select(last) } label: { Text("This week").minimumTapTarget() }
                            .font(RunType.footnote).foregroundStyle(RunStyle.accentText).frame(minHeight: 44)
                    } else {
                        Text("12 weeks").font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
                            .frame(minHeight: 44)
                    }
                }
                VStack(alignment: .leading, spacing: Space.x4) {
                    Text(period(week)).font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
                    HStack(alignment: .firstTextBaseline, spacing: Space.x8) {
                        Text("\(Int(week.minutes))").font(.largeTitle.bold()).monospacedDigit()
                            .foregroundStyle(week.minutes >= 150 ? RunStyle.positiveText : RunStyle.accentText)
                        Text("of 150 min").font(RunType.subheadline).foregroundStyle(RunStyle.secondaryText)
                    }
                }.accessibilityElement(children: .combine)
                chart
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Space.x16) { legend }
                    VStack(alignment: .leading, spacing: Space.x8) { legend }
                }
                Text("Moderate minutes count once, vigorous minutes twice.")
                    .font(RunType.caption).foregroundStyle(RunStyle.secondaryText)
                Divider()
                NavigationLink {
                    WeeklyClimbView(startingWeek: week.id)
                } label: {
                    HStack(spacing: Space.x12) {
                        if !typeSize.isAccessibilitySize {
                            Image(systemName: "chart.xyaxis.line").font(.title2).foregroundStyle(RunStyle.accentText)
                        }
                        VStack(alignment: .leading, spacing: Space.x4) {
                            Text("Compare weeks").font(RunType.headline)
                            Text("Active time, distance and elevation gain")
                                .font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.forward").font(.footnote.bold()).foregroundStyle(RunStyle.secondaryText)
                    }.frame(minHeight: 44).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityIdentifier("progress.compareWeeks")
                Divider()
                if week.workouts.isEmpty {
                    Text("No workouts saved for this week.").font(RunType.subheadline)
                        .foregroundStyle(RunStyle.secondaryText).frame(minHeight: 44)
                } else {
                    Button {
                        withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) { expanded.toggle() }
                    } label: {
                        HStack {
                            let time = Duration.seconds(week.activeSeconds.rounded())
                                .formatted(.units(allowed: [.hours, .minutes, .seconds], width: .abbreviated, maximumUnitCount: 2))
                            Text("\(week.workouts.count) \(week.workouts.count == 1 ? "workout" : "workouts") · \(time) active")
                            Spacer(minLength: Space.x8)
                            Image(systemName: expanded ? "chevron.up" : "chevron.down")
                        }.font(.subheadline.weight(.semibold)).frame(minHeight: 44).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityValue(expanded ? "Expanded" : "Collapsed")
                        .accessibilityHint("Show or hide workouts for the selected week")
                    if expanded {
                        SavedWorkoutCard(workouts: week.workouts, selectWorkout: { workout = $0 })
                            .padding(.horizontal, -Space.x12)
                    }
                }
            }.emberCard()
                .sheet(item: $workout) { WorkoutSummarySheet(workoutID: $0.id) }
        }
    }

    private func period(_ week: ActivityWeek) -> String {
        if week.id == weeks.last?.id { return "This week" }
        return "Week of \(week.id.formatted(.dateTime.month(.abbreviated).day().year()))"
    }

    private func select(_ newIndex: Int) {
        guard weeks.indices.contains(newIndex) else { return }
        selected = newIndex == last ? nil : weeks[newIndex].id
    }

    private var chart: some View {
        VStack(spacing: Space.x8) {
            TimelineScrubber { fraction in
                select(min(last, Int(fraction * Double(weeks.count))))
            } content: {
                GeometryReader { geometry in
                    let height = geometry.size.height
                    let goalY = height * (1 - 150 / maximum)
                    HStack(alignment: .bottom, spacing: 0) {
                        ForEach(Array(weeks.enumerated()), id: \.element.id) { offset, week in
                            bar(week, selected: index == offset, height: height)
                        }
                    }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    ProgressDash().stroke(RunStyle.goal.opacity(0.7), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                        .frame(height: 1).offset(y: goalY)

                }
            }
            .frame(height: 158)
            .overlay(alignment: .trailing) {
                Text("150").font(.caption2.weight(.medium)).foregroundStyle(RunStyle.positiveText)
                    .offset(x: 29, y: 158 * (0.5 - 150 / maximum)).allowsHitTesting(false)
            }
            .padding(.trailing, 30)
            HStack {
                ForEach([0, 4, 8, 11], id: \.self) { tick in
                    if tick > 0 { Spacer(minLength: 0) }
                    if weeks.indices.contains(tick) {
                        Text(tick == last ? "This week" : weeks[tick].id.formatted(.dateTime.month(.abbreviated).day()))
                            .font(.caption2).foregroundStyle(RunStyle.secondaryText)
                    }
                }
            }.padding(.trailing, 30)
        }.dynamicTypeSize(...DynamicTypeSize.xLarge)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Weekly activity. \(weeks.filter { $0.minutes >= 150 }.count) of the last 12 weeks reached 150 minutes.")
            .accessibilityValue("\(period(weeks[index])), \(Int(weeks[index].minutes)) activity minutes.")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: select(index + 1)
                case .decrement: select(index - 1)
                @unknown default: break
                }
            }.accessibilityIdentifier("progress.week")
    }

    private func bar(_ week: ActivityWeek, selected: Bool, height: CGFloat) -> some View {
        let color = week.minutes >= 150 ? RunStyle.goal : RunStyle.orange
        let barHeight = week.minutes > 0 ? max(3, height * week.minutes / maximum) : 3
        return RoundedRectangle(cornerRadius: 4)
            .fill(week.minutes == 0 ? RunStyle.graphite : color.opacity(selected ? 1 : 0.6))
            .frame(height: barHeight).padding(.horizontal, 3)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .background(.white.opacity(selected ? 0.08 : 0), in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.white.opacity(selected ? 0.85 : 0), lineWidth: 1.5))
    }

    @ViewBuilder private var legend: some View {
        key("150+ minutes", color: RunStyle.goal)
        key("Under 150", color: RunStyle.orange)
    }
    private func key(_ title: String, color: Color) -> some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(title).font(RunType.caption).foregroundStyle(RunStyle.secondaryText)
        }
    }
}

struct TrainingWindowCard: View {
    let history: TrainingWindows
    let units: RunUnits
    let sample: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if !history.recent.isEmpty || !history.previous.isEmpty {
            VStack(alignment: .leading, spacing: Space.x16) {
                VStack(alignment: .leading, spacing: Space.x4) {
                    Text(sample ? "Training trends · Sample" : "Training trends")
                        .font(RunType.headline).accessibilityAddTraits(.isHeader)
                    Text("Previous 28 days → Last 28 days through today")
                        .font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
                }
                let old = history.previous
                let new = history.recent
                row("Activity days", prior: Double(old.days), current: Double(new.days)) { "\(Int($0))" }
                row("Active minutes", prior: old.active, current: new.active) { "\($0 < 60 && $0 > 0 ? "<1" : String(Int($0 / 60))) min" }
                row("Longest workout", prior: old.longest, current: new.longest) { $0 == 0 ? "—" : WorkoutRecord.clock($0) }
                Divider()
                if let pace = history.pace {
                    let previous = (pace.previous * units.metersPerDistance).rounded()
                    let recent = (pace.recent * units.metersPerDistance).rounded()
                    let diff = recent - previous
                    Text("Average pace · \(WorkoutKind.displayName(pace.title))").font(RunType.headline)
                    Text("\(WorkoutRecord.clock(previous)) → \(WorkoutRecord.clock(recent)) /\(units.distanceSymbol)")
                        .monospacedDigit().font(RunType.stat)
                    Text(diff == 0 ? "Same pace across \(pace.count) matched workouts."
                         : "\(Int(abs(diff))) sec/\(units.distanceSymbol) \(diff < 0 ? "faster" : "slower") across \(pace.count) workouts with the same intervals. Routes may differ.")
                        .font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
                } else {
                    Text("Pace needs two complete outdoor recordings of the same plan in each period. Each needs at least \(units.courseDistance(0.1)) of unedited GPS distance with no signal gaps.")
                        .font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
                }
                Text("An activity day includes a workout of 10 minutes or more.")
                    .font(RunType.caption).foregroundStyle(RunStyle.secondaryText)
            }.emberCard(accentTop: true).accessibilityIdentifier("progress.trainingWindows")
        }
    }

    private func row(_ title: String, prior: Double, current: Double, format: (Double) -> String) -> some View {
        let maximum = max(1, max(current, prior))
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.x4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Space.x8))
        return VStack(alignment: .leading, spacing: Space.x8) {
            layout {
                Text(title).font(RunType.subheadline)
                if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
                HStack {
                    Text(format(prior)).foregroundStyle(RunStyle.secondaryText)
                    Image(systemName: "arrow.right").font(.caption)
                    Text(format(current)).foregroundStyle(RunStyle.accentText)
                }.font(RunType.headline).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
            }
            GeometryReader { geo in
                VStack(alignment: .leading, spacing: 3) {
                    Capsule().fill(RunStyle.secondaryText.opacity(0.55)).frame(width: geo.size.width * prior / maximum, height: 3)
                    Capsule().fill(RunStyle.orange).frame(width: geo.size.width * current / maximum, height: 5)
                }
            }.frame(height: 11)
        }.accessibilityElement(children: .ignore)
            .accessibilityLabel(title).accessibilityValue("Previous \(format(prior)), recent \(format(current))")
    }
}
