import SwiftUI

struct PerformanceLink: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    var week: Date?
    var recap = false
    var body: some View {
        NavigationLink {
            PerformanceView(week: week, recap: recap)
        } label: {
            HStack(spacing: Space.x12) {
                if !typeSize.isAccessibilitySize {
                    Image(systemName: "mountain.2.fill").foregroundStyle(RunStyle.accentText).font(.title2)
                }
                VStack(alignment: .leading, spacing: Space.x4) {
                    Text(recap ? "Sunday recap" : "Your week on the mountain").font(RunType.headline)
                    Text(recap ? PerformanceReport.recapSunday(at: store.currentDate).formatted(date: .abbreviated, time: .omitted) :
                         "Endurance, heart rate and personal records").font(RunType.footnote)
                        .foregroundStyle(RunStyle.secondaryText)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward").font(.footnote.bold())
            }.emberCard(accentTop: true)
        }.buttonStyle(.plain).accessibilityIdentifier("progress.performance")
    }
}

private struct PerformanceView: View {
    let week: Date?
    let recap: Bool
    @Environment(EleRunStore.self) private var store
    @State private var selected: WorkoutRecord?
    private var units: RunUnits { store.preferences.units }

    var body: some View {
        let now = Date.now
        let sunday = PerformanceReport.recapSunday(at: store.currentDate)
        let isSunday = Calendar.current.isDate(sunday, inSameDayAs: now)
        let anchor = recap ? sunday : (week ?? now)
        let report = PerformanceReport(store.state.workouts, weekOf: anchor, now: now)
        ScrollView {
            VStack(alignment: .leading, spacing: Space.x16) {
                if store.state.isDemo { Chip(title: "Sample data") }
                if recap || week != nil || isSunday {
                    recapCard(report, live: Calendar.current.isDate(report.week, inSameDayAs: MondayWeek.containing(now, calendar: .current).start))
                }
                overview(report)
                if !recap, week == nil, !isSunday { PerformanceLink(recap: true) }
                endurance(report)
                heart(report)
                if !store.state.isDemo, week == nil, !recap {
                    RecoveryReadings(workouts: store.state.workouts).id(store.planVersion)
                }
                records(report)
                if week == nil, !recap, !store.state.isDemo {
                    ExpeditionLink()
                    RunnerUnlockProgress()
                }
            }.padding(Space.x20).background(alignment: .top) { AmbientGlow() }
        }
        .navigationTitle(recap ? "Sunday recap" : "Weekly report").navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar).emberScreen()
        .sheet(item: $selected) { WorkoutSummarySheet(workoutID: $0.id) }
    }

    @ViewBuilder private func recapCard(_ report: PerformanceReport, live: Bool) -> some View {
        let lines = report.recap(units: units)
        if !lines.isEmpty {
            VStack(alignment: .leading, spacing: Space.x8) {
                Label(live ? "Week so far" : "Week in review", systemImage: "mountain.2.fill")
                    .font(RunType.headline).foregroundStyle(RunStyle.accentText)
                ForEach(lines, id: \.self) { line in
                    Text(line).font(RunType.subheadline).fixedSize(horizontal: false, vertical: true)
                }
                if live { caption("Compared through the same local time last week.") }
            }.emberCard().accessibilityIdentifier("progress.recap")
        }
    }

    private func overview(_ r: PerformanceReport) -> some View {
        let current = r.current
        let comparison = Double(current.days) - Double(r.previous.days)
        return VStack(alignment: .leading, spacing: Space.x12) {
            Text("Your week on the mountain").font(RunType.title)
            Text("Week of \(r.week.formatted(date: .abbreviated, time: .omitted))")
                .font(RunType.subheadline).foregroundStyle(RunStyle.secondaryText)
            if current.records.isEmpty {
                Text(week == nil && !recap ? "Save a workout to start this week’s report." : "No workouts were saved this week.").font(RunType.body)
            } else {
                Text(WeekComparison.Metric.time.format(current.seconds, units: units))
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    .foregroundStyle(RunStyle.accentText)
                Text("Active time across \(current.records.count) \(current.records.count == 1 ? "workout" : "workouts")")
                HStack(spacing: 5) {
                    ForEach(0..<7, id: \.self) { index in
                        let day = Calendar.current.date(byAdding: .day, value: index, to: r.week) ?? r.week
                        let active = current.records.contains { $0.seconds >= 600 && Calendar.current.isDate($0.date, inSameDayAs: day) }
                        VStack(spacing: 5) {
                            Text(day.formatted(.dateTime.weekday(.narrow))).font(RunType.caption)
                            Image(systemName: active ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(active ? RunStyle.positiveText : RunStyle.secondaryText)
                        }.frame(maxWidth: .infinity).accessibilityHidden(true)
                    }
                }.dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                Text("\(current.days) active \(current.days == 1 ? "day" : "days") · \(comparison == 0 ? "Same as last week" : "\(Int(abs(comparison))) \(comparison > 0 ? "more" : "fewer") than last week")")
                caption("A day counts with a workout of 10 minutes or more. Weeks in progress compare through the same local time.")
            }
        }.font(RunType.subheadline).emberCard(accentTop: true)
    }

    private func endurance(_ r: PerformanceReport) -> some View {
        VStack(alignment: .leading, spacing: Space.x12) {
            Text("Endurance and pace").font(RunType.headline)
            if let jog = r.current.longestJog {
                Text("Longest jog interval without a recorded pause · \(WorkoutRecord.clock(jog))")
                if let prior = r.previous.longestJog {
                    caption("Last week · \(WorkoutRecord.clock(prior))")
                }
            } else { caption("Finish a full timed jog interval without a recorded pause to see it here.") }
            if r.current.planned > 0 {
                Text("\(r.current.completed) of \(r.current.planned) recorded plans completed")
                caption("Last week · \(r.previous.completed) of \(r.previous.planned)")
            }
            Divider()
            if let pace = r.pace {
                let a = (pace.before * units.metersPerDistance).rounded()
                let b = (pace.after * units.metersPerDistance).rounded()
                Text("\(WorkoutRecord.clock(a)) → \(WorkoutRecord.clock(b)) /\(units.distanceSymbol)")
                    .monospacedDigit().font(RunType.headline)
                Text(a == b ? "Same average pace" : "\(Int(abs(b - a))) sec/\(units.distanceSymbol) \(b < a ? "faster" : "slower")")
                    .foregroundStyle(RunStyle.accentText)
                caption("Across \(pace.count) complete GPS workouts with matching intervals. Routes may differ.")
            } else { caption("Pace compares the same completed outdoor plan in both weeks. Edited distances and GPS gaps are excluded.") }
        }.font(RunType.subheadline).emberCard()
    }

    private func heart(_ r: PerformanceReport) -> some View {
        VStack(alignment: .leading, spacing: Space.x8) {
            Text("Heart rate at a similar pace").font(RunType.headline)
            if let pair = r.pulse {
                Text("\(Int(pair.before.rounded())) → \(Int(pair.after.rounded())) bpm").font(.title2.bold()).monospacedDigit()
                caption("Average per workout across \(pair.count) matched outings. Routes, weather and sensors can affect the readings.")
            } else {
                Text("Waiting for comparable recordings").font(RunType.subheadline)
            }
            caption("Two 28-day periods ending with this week. Each needs two complete recordings of the same plan with heart rate coverage and GPS speed within 5% of the reference workout.")
        }.emberCard()
    }

    private func records(_ r: PerformanceReport) -> some View {
        VStack(alignment: .leading, spacing: Space.x12) {
            Text("Personal records").font(RunType.headline)
            caption("Through this week. Tap a record to see the workout.")
            if r.bests.isEmpty { Text("No records yet.").font(RunType.subheadline) }
            ForEach(r.bests) { best in
                Button { selected = best.workout } label: {
                    VStack(alignment: .leading, spacing: Space.x4) {
                        Text(best.kind.rawValue).font(RunType.subheadline)
                        HStack {
                            Text(best.formatted(units: units)).font(RunType.headline).foregroundStyle(RunStyle.accentText)
                            Spacer()
                            Image(systemName: "chevron.forward").font(.caption)
                        }
                        caption(best.workout.date.formatted(date: .abbreviated, time: .omitted))
                    }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }.emberCard()
    }

    private func caption(_ text: String) -> some View {
        Text(text).font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
    }
}

private struct RecoveryReadings: View {
    let workouts: [WorkoutRecord]
    @Environment(EleRunStore.self) private var store
    @State private var results: [RecoveryPair]?
    @State private var loading = false
    @State private var request: UUID?

    var body: some View {
        VStack(alignment: .leading, spacing: Space.x12) {
            Text("Heart rate recovery").font(RunType.headline)
            Text("Compare readings at the end of activity and about a minute later for your last five recorded workouts. Uses matching sources in Apple Health.")
            if store.preferences.healthRequested == true, store.health.isAvailable {
                if let results {
                    if results.isEmpty { Text("No matching readings found. Your sensor may stop collecting when the workout ends.") }
                    ForEach(results) { pair in
                        VStack(alignment: .leading, spacing: Space.x4) {
                            Text(pair.id.formatted(date: .abbreviated, time: .shortened))
                            Text("\(pair.initial) → \(pair.later) bpm").font(RunType.headline).monospacedDigit()
                            Text("\(pair.seconds) seconds apart · \(pair.source)").foregroundStyle(RunStyle.secondaryText)
                        }
                    }
                }
                Button(loading ? "Checking…" : "Check Apple Health") { request = UUID() }
                    .buttonStyle(SecondaryButtonStyle()).disabled(loading)
            } else { Text("Apple Health readings are unavailable.").foregroundStyle(RunStyle.secondaryText) }
        }.font(RunType.footnote).emberCard()
        .task(id: request) {
            guard request != nil, store.preferences.healthRequested == true, !store.state.isDemo else { return }
            loading = true
            defer { loading = false }
            var pairs: [RecoveryPair] = []
            var seen = Set<Date>()
            let windows = workouts.compactMap { $0.capture.flatMap(WorkoutHeartRateWindow.init) }
                .sorted { $0.end > $1.end }
            for window in windows.prefix(5) {
                guard !Task.isCancelled, let end = window.activeIntervals.last?.end,
                      end.timeIntervalSinceNow <= -70, seen.insert(end).inserted,
                      !windows.contains(where: { $0.start > end && $0.start <= end.addingTimeInterval(70) })
                else { continue }
                let readings = await store.health.workoutHeartRate(start: end.addingTimeInterval(-12),
                    end: end.addingTimeInterval(70), pauses: []) ?? []
                if let pair = RecoveryPair(end: end, readings: readings.map({
                    RecoveryPair.Sample(time: $0.date, bpm: $0.value, source: $0.source)
                })) { pairs.append(pair) }
            }
            if !Task.isCancelled { results = pairs }
        }
    }
}
