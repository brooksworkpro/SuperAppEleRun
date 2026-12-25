import SwiftUI

struct WorkoutSummarySheet: View {
    let workoutID: UUID
    var body: some View {
        NavigationStack { WorkoutSummaryView(workoutID: workoutID) }.emberScreen()
    }
}

/// Every summary resolves the current saved record, including after an edit.
struct WorkoutSummaryView: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    let workoutID: UUID
    var receipt: WorkoutSaveReceipt? = nil
    var goAgain: ((WorkoutRecord) -> Void)? = nil
    var done: (() -> Void)? = nil
    @State private var editing: WorkoutRecord?
    @State private var repeatRequest: WorkoutRecord?
    @State private var ghostRequest: RouteGhost?
    @State private var ghostUnavailable = false
    @State private var sharing = false
    @State private var highlight: ClimbHighlight?
    @State private var routePresented = false
    @State private var replay: WorkoutReplay?
    @State private var confirmed = false
    private var workout: WorkoutRecord? { store.state.workouts.first { $0.id == workoutID } }
    /// With every point and reading from the workout file, for the route, splits and charts.
    /// The journal's summary when the file can't be read.
    private var capture: WorkoutCapture? { workout.flatMap { store.fullCapture(of: $0) ?? $0.capture } }
    private var justSaved: Bool { receipt != nil }
    private var units: RunUnits { store.preferences.units }
    private var hasRoute: Bool { capture.map { $0.mode == .outdoor && $0.points.count > 1 } ?? false }

    var body: some View {
        // A stack keeps its sheets while empty, so deleting the workout from the editor can close it.
        ZStack {
            if let workout { summary(workout) }
        }
        .navigationTitle("").navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(justSaved)
        .toolbar {
            if !justSaved {
                ToolbarItem(placement: .topBarLeading) { AppBackButton() }
            }
            ToolbarItem(placement: .topBarTrailing) { Button("Edit") { editing = workout } }
        }
        .toolbarBackground(hasRoute ? .hidden : .visible, for: .navigationBar)
        .sheet(item: $editing, onDismiss: closeIfDeleted) { WorkoutEditor(record: $0, units: units) }
        .sheet(item: $repeatRequest) { WorkoutFlowView(repeating: $0) }
        .sheet(item: $ghostRequest) { ghost in
            if let workout, workout.id == ghost.id {
                WorkoutFlowView(repeating: workout, ghost: ghost)
            }
        }
        .alert("Route comparison unavailable", isPresented: $ghostUnavailable) {
            Button("OK", role: .cancel) { }
        } message: {
            Text("Choose an outdoor workout with its original time and distance, a clear starting fix and at least \(units.courseDistance(0.06)) of GPS.")
        }
        .sheet(isPresented: $sharing) {
            if let workout, !store.state.isDemo,
               let full = ClimbCardData(workout, units: units, includeDistance: true),
               let timeOnly = ClimbCardData(workout, units: units, includeDistance: false) {
                ClimbShareSheet(full: full, timeOnly: timeOnly, range: store.mountain)
            }
        }
        .sheet(item: $replay) { recording in
            WorkoutReplayView(replay: recording, units: units)
        }
        .fullScreenCover(isPresented: $routePresented) {
            if let capture { WorkoutRouteScreen(capture: capture) }
        }
        .alert("Apple Health", isPresented: Binding(
            get: { store.health.exportMessage != nil }, set: { if !$0 { store.health.exportMessage = nil } }
        )) { Button("OK", role: .cancel) { store.health.exportMessage = nil } }
        message: { Text(store.health.exportMessage ?? "") }
        .task {
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.3)) { confirmed = true }
            await store.refreshWorkoutHeartRate(workoutID)
        }
    }

    private func summary(_ workout: WorkoutRecord) -> some View {
        ScrollView {
            VStack(spacing: 0) {
                if hasRoute, !justSaved, let capture { routeHero(capture) }
                cards(workout).padding(20)
            }
            .background(alignment: .top) { if !hasRoute { AmbientGlow() } }
        }
        .scrollBounceBehavior(.basedOnSize).labeledContentStyle(AdaptiveLabeledStyle())
        .safeAreaInset(edge: .bottom, spacing: 0) { bottomActions(workout) }
        .emberScreen()
    }

    private func routeHero(_ capture: WorkoutCapture) -> some View {
        Button { routePresented = true } label: {
            WorkoutRouteView(capture: capture, rounded: false).allowsHitTesting(false)
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    HStack {
                        WorkoutIntervalLegend(points: capture.points).padding(12).background(.regularMaterial, in: Capsule())
                        Spacer()
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(RunType.headline).padding(12).background(.regularMaterial, in: Circle())
                    }
                    .padding(20)
                    .background {
                        LinearGradient(colors: [.clear, RunStyle.canvas(scheme)], startPoint: .top, endPoint: .bottom)
                    }
                }
                .frame(height: 320)
                // The map ignores touches so it can't pan here; the whole picture still opens it.
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel("Expand workout route")
    }

    private func cards(_ workout: WorkoutRecord) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            header(workout)
            if justSaved, !store.state.isDemo, let recap = TrainingRecap(workout) {
                FinishClimb(recap: recap, mountain: store.mountain,
                            time: .at(workout.capture?.startedAt ?? workout.date), highlight: highlight)
                    .task(id: workout) {
                        highlight = ClimbHighlight.earned(workout, recap: recap, history: store.state.workouts,
                                                          isDemo: store.state.isDemo)
                    }
            }
            if justSaved, !store.state.isDemo, workout.date <= .now {
                let measure = store.finishMeasure(for: workout)
                if let amount = measure.contribution(workout) {
                    ExpeditionLink(contribution: .init(id: workout.id, amount: amount), measure: measure)
                }
            }
            if justSaved, hasRoute, let capture {
                routeHero(capture).clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            }
            if let timeline = WorkoutReplay.recordedTimeline(workout) {
                replayButton(workout, timeline: timeline)
            }
            if !justSaved, hasRoute, workout.repeatPlan != nil, workout.distanceWasEdited != true,
               let saved = workout.capture, saved.distanceMeters >= 60,
               let original = saved.recordedSeconds, abs(original - workout.seconds) < 1,
               !store.safetyHold, !store.state.isDemo, store.state.activeSession == nil {
                Button {
                    if let capture, let ghost = RouteGhost(workout: workout, capture: capture) {
                        ghostRequest = ghost
                    } else { ghostUnavailable = true }
                } label: {
                    HStack(spacing: Space.x12) {
                        if !typeSize.isAccessibilitySize {
                            Image(systemName: "figure.run").font(.title2).foregroundStyle(RunStyle.accentText)
                        }
                        VStack(alignment: .leading, spacing: Space.x4) {
                            Text("Run with Ghost").font(RunType.headline)
                            Text("Repeat this route and compare active time at the same distance.")
                                .font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.forward").font(.footnote.bold())
                    }.emberCard().contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityIdentifier("workout.ghost")
            }
            WorkoutSummaryStats(workout: workout, units: units, reveal: justSaved)
            if let receipt, !store.state.isDemo, !store.safetyHold, workout.capture != nil {
                let lead = workout.distanceWasEdited == true ? nil : receipt.ghostLead
                if let lead {
                    Label("\(WorkoutRecord.clock(Double(lead))) ahead of Ghost at the last matched GPS point",
                          systemImage: "figure.run").font(RunType.headline)
                        .fixedSize(horizontal: false, vertical: true).emberCard()
                }
                let moment = CoachMoment.finish(workout, highlight: highlight,
                    summit: !store.expedition(store.finishMeasure(for: workout)).earned(by: workout.id).isEmpty,
                    reward: !receipt.unlocks.isEmpty || !receipt.medals.isEmpty,
                    history: store.state.workouts, ghostLead: lead)
                CoachNote(moment: moment).emberCard()
            }
            if !store.state.isDemo, (1...86_400).contains(workout.seconds) {
                Button { sharing = true } label: {
                    Label("Share your climb", systemImage: "square.and.arrow.up")
                }.buttonStyle(SecondaryButtonStyle()).accessibilityIdentifier("workout.shareClimb")
            }
            if justSaved, let next = NextSessionPreview(after: workout, state: store.state,
                                                        cardio: store.cardioStatus, nextCheck: store.nextCheck) {
                NextSessionCard(preview: next)
            }
            feelingCard(workout)
            intervalsCard(workout)
            if let capture {
                WorkoutSplitsCard(capture: capture, units: units)
                WorkoutElevationChart(capture: capture, units: units)
            }
            WorkoutSummaryDetails(workout: workout, units: units,
                healthConnected: !store.state.isDemo && store.preferences.healthRequested == true && store.health.isAvailable,
                checkingHeartRate: store.checkingWorkoutHeartRate.contains(workoutID),
                checkHeartRate: { Task { await store.refreshWorkoutHeartRate(workoutID, recentOnly: false) } })
            if let receipt {
                WorkoutSummaryRewards(unlocks: receipt.unlocks, medals: receipt.medals, levelMessage: receipt.levelMessage)
                WorkoutActivityFact(workout: workout)
            }
            if !store.state.isDemo && store.health.isAvailable { healthCard(workout) }
        }
    }

    private func replayButton(_ workout: WorkoutRecord, timeline: SessionTimeline) -> some View {
        Button {
            if let capture { replay = WorkoutReplay(workout: workout, capture: capture) }
        } label: {
            VStack(spacing: Space.x12) {
                AdaptiveRow {
                    Image(systemName: "play.fill").font(RunType.subheadline).foregroundStyle(RunStyle.actionLabel)
                        .dynamicTypeSize(...DynamicTypeSize.xLarge)
                        .frame(width: 40, height: 40).background(RunStyle.orange, in: Circle())
                    Text("Replay workout").font(RunType.headline)
                    Spacer(minLength: 0)
                    Text(WorkoutRecord.clock(timeline.duration)).font(RunType.footnote)
                        .foregroundStyle(RunStyle.secondaryText).monospacedDigit()
                }
                SessionProfile(timeline: timeline).frame(height: 32)
            }.emberCard(padding: Space.x16, accentTop: true).contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityLabel("Replay workout")
            .accessibilityValue("\(WorkoutRecord.clock(timeline.duration)) recorded active time")
            .accessibilityIdentifier("workout.replay")
    }

    private func header(_ workout: WorkoutRecord) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(WorkoutKind.displayName(workout.title)).font(RunType.largeTitle)
            Text(dateLine(workout)).font(RunType.subheadline).foregroundStyle(.secondary)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { chips(workout) }
                VStack(alignment: .leading, spacing: 8) { chips(workout) }
            }
        }.padding(.bottom, 8)
            .accessibilityIdentifier(justSaved ? "workout.savedConfirmation" : "workout.summary")
    }

    @ViewBuilder private func chips(_ workout: WorkoutRecord) -> some View {
        if justSaved {
            Label("Saved", systemImage: "checkmark.circle.fill")
                .font(RunType.footnote).foregroundStyle(RunStyle.positiveText)
                .padding(.horizontal, 12).frame(minHeight: 36).background(RunStyle.elevated, in: Capsule())
                .scaleEffect(confirmed || reduceMotion ? 1 : 0.97)
        }
        if (!justSaved || store.state.isDemo || TrainingRecap(workout) == nil),
           let phases = workout.training?.plan?.phases {
            let jogs = phases.filter { $0.resolvedKind == .jog }
            if !jogs.isEmpty {
                Text("\(completedJogs(workout, phases: phases)) of \(jogs.count) jogs")
                    .font(RunType.footnote).foregroundStyle(RunStyle.accentText)
                    .padding(.horizontal, 12).frame(minHeight: 36).background(RunStyle.elevated, in: Capsule())
            }
        }
    }

    private func feelingCard(_ workout: WorkoutRecord) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("How it felt").font(RunType.headline)
            LabeledContent("Effort", value: workout.effort.rawValue)
            if let training = workout.training {
                LabeledContent("Session", value: training.feeling?.title ?? "Skipped")
            }
            Divider()
            Text(store.weekInterval.contains(workout.date)
                 ? "\(Int(workout.heartMinutes)) activity minutes toward this week’s 150."
                 : "\(Int(workout.heartMinutes)) activity minutes.")
                .font(RunType.footnote).foregroundStyle(.secondary)
        }.emberCard()
    }

    @ViewBuilder private func intervalsCard(_ workout: WorkoutRecord) -> some View {
        if let plan = workout.training?.plan, !plan.phases.isEmpty {
            VStack(alignment: .leading, spacing: 16) {
                Text("Intervals").font(RunType.headline)
                IntervalBar(phases: plan.phases, height: 20)
                Text(plan.reason).font(RunType.footnote).foregroundStyle(.secondary)
                let paces = RouteIntervalPaces(capture: workout.capture)
                if workout.capture?.mode == .indoor || !paces.hasUsablePoints {
                    Text(TodayPhaseSummary.text(plan.phases)).font(RunType.subheadline).foregroundStyle(.secondary)
                } else {
                    WorkoutIntervalPaceRows(paces: paces, units: units)
                }
                if plan.isInterval, store.preferences.medicationAffectsHeartRate != true, let capture,
                   Self.showsEffortTime(capture) {
                    EffortHeartRateRows(capture: capture, phases: plan.phases,
                                        target: LiveHeartRate.target(age: store.profile.currentAge(at: workout.date)))
                }
            }.emberCard()
        }
    }

    /// Time in the target per effort: on iOS 26+ (as before), and on earlier iOS when the
    /// Apple Watch sent live readings.
    private static func showsEffortTime(_ capture: WorkoutCapture) -> Bool {
        if #available(iOS 26, *) { return true }
        return capture.liveHeartRate == true
    }

    private func healthCard(_ workout: WorkoutRecord) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                guard let saved = store.state.workouts.first(where: { $0.id == workoutID }) else { return }
                Task { await store.health.export(store.recordWithSeries(saved)) }
            } label: {
                HStack {
                    Label("Save workout to Apple Health", systemImage: "heart")
                    Spacer()
                    if store.health.busy { ProgressView() }
                }
            }.buttonStyle(SecondaryButtonStyle()).disabled(store.health.busy)
            Text("Re-exporting updates the same workout. Edited times don’t change your route.")
                .font(RunType.caption).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private func bottomActions(_ workout: WorkoutRecord) -> some View {
        let canRepeat = store.state.activeSession == nil && !store.safetyHold
        if canRepeat || justSaved { // An empty bar would still paint its background over the text.
            VStack(spacing: 12) {
                if canRepeat {
                    Button("Go again") { prepareRepeat(workout) }.buttonStyle(SecondaryButtonStyle())
                        .accessibilityIdentifier(justSaved ? "workout.savedGoAgain" : "workout.historyGoAgain")
                    if workout.repeatPlan == nil {
                        Text("No saved intervals to repeat. Choose a new workout.")
                            .font(RunType.caption).foregroundStyle(.secondary)
                    }
                }
                if justSaved {
                    PrimaryButton(title: "Done", symbol: "checkmark") { if let done { done() } else { dismiss() } }
                        .accessibilityIdentifier("workout.savedContinue")
                }
            }.padding(.horizontal, 20).padding(.vertical, 12).background { CanvasBarBackground() }
        }
    }

    private func prepareRepeat(_ workout: WorkoutRecord) {
        if let goAgain { goAgain(workout) }
        else { repeatRequest = workout }
    }
    private func closeIfDeleted() { if workout == nil { dismiss() } }

    private func completedJogs(_ workout: WorkoutRecord, phases: [WorkoutPhase]) -> Int {
        var elapsed = 0.0
        var count = 0
        for phase in phases {
            elapsed += phase.seconds
            if phase.resolvedKind == .jog, elapsed <= (workout.capture?.recordedSeconds ?? workout.seconds) { count += 1 }
        }
        return count
    }

    private func dateLine(_ workout: WorkoutRecord) -> String {
        let date = workout.date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())
        guard let end = workout.completedEndDate else {
            return date + " · " + workout.date.formatted(date: .omitted, time: .shortened)
        }
        if !Calendar.current.isDate(end, inSameDayAs: workout.date) {
            return date + " · " + workout.date.formatted(date: .omitted, time: .shortened)
                + "–" + end.formatted(date: .abbreviated, time: .shortened)
        }
        let formatter = DateIntervalFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return date + " · " + formatter.string(from: workout.date, to: end)
    }
}
