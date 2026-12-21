import SwiftUI

/// The selected column in Progress opens this week against the week before it.
struct WeeklyClimbView: View {
    @Environment(EleRunStore.self) private var store
    let startingWeek: Date
    @State private var selectedWeek: Date?
    @State private var metric = WeekComparison.Metric.time
    @State private var workout: WorkoutRecord?
    @State private var selectedDay: Int?

    var body: some View {
        TimelineView(.everyMinute) { clock in
            let now = clock.date
            let monday = MondayWeek.containing(now).start
            let weeks = (0..<12).compactMap { Calendar.current.date(byAdding: .day, value: -7 * $0, to: monday) }
            let anchor = MondayWeek.containing(selectedWeek ?? startingWeek).start
            let offset = weeks.firstIndex(of: anchor) ?? 0
            let chart = WeekComparison(workouts: store.state.workouts, weekOf: weeks[offset], now: now, metric: metric)
            let index = min(selectedDay ?? 6, chart.current.count - 1)
            ScrollView {
                VStack(alignment: .leading, spacing: Space.x16) {
                    if store.state.isDemo { Chip(title: "Sample data") }
                    weekPicker(weeks, offset: offset)
                    Picker("Compare", selection: $metric) {
                        ForEach(WeekComparison.Metric.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }.pickerStyle(.segmented).accessibilityIdentifier("progress.weeklyMetric")
                    WeeklyClimbCard(chart: chart, index: index, units: store.preferences.units) { selectedDay = $0 }
                    if metric == .ascent { ExpeditionLink(measure: .elevation) }
                    PerformanceLink(week: weeks[offset])
                    Text("Workouts on \(chart.current[index].date.formatted(.dateTime.weekday(.wide)))")
                        .font(RunType.headline).accessibilityAddTraits(.isHeader)
                    records(chart.current[index])
                    records(chart.previous[index])
                }
                .padding(Space.x20)
                .background(alignment: .top) { AmbientGlow() }
            }
        }
        .navigationTitle("Weekly climb").navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar, .tabBar)
        .emberScreen()
        .sheet(item: $workout) { WorkoutSummarySheet(workoutID: $0.id) }
    }

    private func weekPicker(_ weeks: [Date], offset: Int) -> some View {
        func choose(_ week: Date) {
            selectedDay = nil
            selectedWeek = week
        }
        return HStack(spacing: Space.x8) {
            Button { choose(weeks[offset + 1]) } label: {
                Image(systemName: "chevron.backward").frame(width: 44, height: 44).background(RunStyle.surface, in: Circle())
            }.disabled(offset + 1 >= weeks.count).accessibilityLabel("Earlier week")
            Spacer(minLength: 0)
            Menu {
                ForEach(weeks, id: \.self) { start in
                    Button {
                        choose(start)
                    } label: {
                        let title = start == weeks.first ? "This week" : start.formatted(.dateTime.month().day().year())
                        if start == weeks[offset] { Label(title, systemImage: "checkmark") } else { Text(title) }
                    }
                }
            } label: {
                HStack(spacing: Space.x8) {
                    VStack(spacing: Space.x4) {
                        Text(offset == 0 ? "This week" : offset == 1 ? "Last week" : "Week of")
                            .font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
                        Text(weeks[offset].formatted(.dateTime.month(.abbreviated).day().year()))
                            .font(RunType.headline).foregroundStyle(RunStyle.primaryText)
                    }
                    Image(systemName: "chevron.down").font(.caption.bold())
                }.frame(minHeight: 44)
            }.accessibilityHint("Choose one of the last twelve weeks")
            Spacer(minLength: 0)
            Button { choose(weeks[offset - 1]) } label: {
                Image(systemName: "chevron.forward").frame(width: 44, height: 44).background(RunStyle.surface, in: Circle())
            }.disabled(offset == 0).accessibilityLabel("Later week")
        }
    }

    @ViewBuilder private func records(_ day: WeekComparison.Day) -> some View {
        VStack(alignment: .leading, spacing: Space.x8) {
            Text(day.date.formatted(.dateTime.month(.abbreviated).day().year()))
                .font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
            if day.workouts.isEmpty {
                Text("No saved workouts in this period.").font(RunType.subheadline)
                    .foregroundStyle(RunStyle.secondaryText).emberCard(padding: Space.x16)
            } else {
                SavedWorkoutCard(workouts: day.workouts, selectWorkout: { workout = $0 })
            }
        }
    }
}

struct WeeklyClimbCard: View {
    let chart: WeekComparison
    let index: Int
    let units: RunUnits
    let select: (Int) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    private var selected: WeekComparison.Day { chart.current[index] }
    private var prior: WeekComparison.Day { chart.previous[index] }

    private var heading: String {
        switch chart.metric {
        case .time: "Active time"
        case .distance: "Distance"
        case .ascent: "Elevation gain"
        }
    }

    private var through: String {
        let day = selected.date.formatted(.dateTime.weekday(.wide))
        if let time = chart.through, index == chart.current.count - 1 {
            return "Through \(day) at \(time.formatted(date: .omitted, time: .shortened))"
        }
        return "Through \(day)"
    }

    private func reading(_ day: WeekComparison.Day) -> String {
        day.cumulative.amount.map { chart.metric.format($0, units: units) } ?? "—"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.x16) {
            VStack(alignment: .leading, spacing: Space.x4) {
                Text(heading).font(RunType.headline).accessibilityAddTraits(.isHeader)
                Text(through).font(RunType.subheadline).foregroundStyle(RunStyle.secondaryText)
            }
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: Space.x16) { totals }
                    .fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .leading, spacing: Space.x12) { totals }
            }
            TimelineScrubber { fraction in
                select(chart.dayIndex(at: fraction))
            } content: {
                WeeklyClimbPlot(chart: chart, index: index)
            }
            .frame(height: typeSize.isAccessibilitySize ? 230 : 192)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Cumulative \(heading.lowercased()) by weekday")
            .accessibilityValue("\(through). Selected week \(reading(selected)). Previous week \(reading(prior)).")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: select(min(index + 1, chart.current.count - 1))
                case .decrement: select(max(index - 1, 0))
                @unknown default: break
                }
            }.accessibilityIdentifier("progress.weeklyChart")
            VStack(alignment: .leading, spacing: Space.x8) {
                Text(chart.comparison(at: index, units: units)).font(RunType.subheadline.weight(.semibold))
                Text("Tap or slide to compare totals since Monday. Workouts count by start time.")
                    .font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
                if chart.metric == .ascent {
                    Text("Outdoor GPS only. Elevation must cover at least 80% of the route, with no GPS gaps or large distance edits.")
                        .font(RunType.caption).foregroundStyle(RunStyle.secondaryText)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }.emberCard(accentTop: true)
    }

    @ViewBuilder private var totals: some View {
        total(selected, current: true)
        total(prior, current: false)
    }

    private func total(_ day: WeekComparison.Day, current: Bool) -> some View {
        let color = current ? RunStyle.accentText : RunStyle.primaryText
        return VStack(alignment: .leading, spacing: Space.x4) {
            HStack(spacing: 6) {
                Path { path in
                    path.move(to: CGPoint(x: 1, y: 4))
                    path.addLine(to: CGPoint(x: 21, y: 4))
                }
                .stroke(color, style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: current ? [] : [4, 4]))
                .frame(width: 22, height: 8)
                Text(current ? (chart.through == nil ? "Selected week" : "This week") : "Previous week")
                    .font(RunType.caption).foregroundStyle(RunStyle.secondaryText)
            }
            Text(reading(day)).font(.title2.bold()).monospacedDigit().foregroundStyle(color)
            if day.cumulative.measured < day.cumulative.count {
                Text("\(day.cumulative.measured) of \(day.cumulative.count) with data")
                    .font(RunType.caption).foregroundStyle(RunStyle.secondaryText)
            }
        }.accessibilityElement(children: .combine)
    }
}

/// A rising trail uses a shared zero and scale for both weeks. Straight segments
/// connect actual daily totals. The empty part of a live week stays empty.
private struct WeeklyClimbPlot: View {
    let chart: WeekComparison
    let index: Int
    @Environment(\.layoutDirection) private var direction

    var body: some View {
        let accent = RunStyle.accentText
        let grid = RunStyle.primaryText.opacity(0.11)
        let reverse = direction == .rightToLeft
        let peak = max(1, chart.current.last?.cumulative.value ?? 0, chart.previous.last?.cumulative.value ?? 0)
        VStack(spacing: Space.x8) {
            Canvas { context, size in
                let floor = size.height - 12
                let width = size.width / 7
                func x(_ i: Int) -> CGFloat { (CGFloat(reverse ? 6 - i : i) + 0.5) * width }
                let selection = CGRect(x: x(index) - width * 0.45, y: 0, width: width * 0.9, height: size.height)
                context.fill(Path(roundedRect: selection, cornerRadius: 10), with: .color(accent.opacity(0.09)))
                for row in 0...3 {
                    let y = floor - (floor - 12) * CGFloat(row) / 3
                    let line = CGRect(x: 0, y: y, width: size.width, height: 1)
                    context.fill(Path(line), with: .color(grid))
                }
                let marker = CGRect(x: x(index) - 0.5, y: 0, width: 1, height: size.height)
                context.fill(Path(marker), with: .color(accent.opacity(0.36)))
                func trace(_ days: [WeekComparison.Day], current: Bool) {
                    guard let first = days.firstIndex(where: { $0.cumulative.measured > 0 }) else { return }
                    let color: Color = current ? accent : .white.opacity(0.75)
                    let points = (first..<days.count).map { i in
                        CGPoint(x: x(i), y: floor - (floor - 12) * days[i].cumulative.value / peak)
                    }
                    var line = Path()
                    line.addLines(points)
                    if current, let a = points.first, let b = points.last {
                        var fill = line
                        fill.addLine(to: CGPoint(x: b.x, y: floor))
                        fill.addLine(to: CGPoint(x: a.x, y: floor))
                        fill.closeSubpath()
                        let gradient = Gradient(colors: [accent.opacity(0.34), accent.opacity(0.015)])
                        context.fill(fill, with: .linearGradient(gradient, startPoint: .zero, endPoint: CGPoint(x: 0, y: floor)))
                    }
                    context.stroke(line, with: .color(color),
                                   style: StrokeStyle(lineWidth: current ? 3 : 1.8, lineCap: .round, lineJoin: .round,
                                                      dash: current ? [] : [4, 5]))
                    for (position, point) in points.enumerated() {
                        let focus = first + position == index
                        let radius: CGFloat = focus ? (current ? 5 : 7) : 2.5
                        let mark = CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2)
                        if focus && current {
                            let halo = Path(ellipseIn: mark.insetBy(dx: -6, dy: -6))
                            context.fill(halo, with: .color(accent.opacity(0.24)))
                        }
                        if !current && focus {
                            context.stroke(Path(ellipseIn: mark), with: .color(color), lineWidth: 2)
                        } else {
                            context.fill(Path(ellipseIn: mark), with: .color(color))
                        }
                    }
                }
                trace(chart.previous, current: false)
                trace(chart.current, current: true)
            }
            HStack(spacing: 0) {
                ForEach(Array(chart.labels.enumerated()), id: \.offset) { i, date in
                    Text(date.formatted(.dateTime.weekday(.narrow)))
                        .font(.caption.bold()).foregroundStyle(i == index ? accent : RunStyle.secondaryText)
                        .frame(maxWidth: .infinity).opacity(i < chart.current.count ? 1 : 0.4)
                }
            }
        }
    }
}
