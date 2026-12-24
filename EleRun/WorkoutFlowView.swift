import SwiftUI

struct WorkoutFlowView: View {
    @Environment(EleRunStore.self) private var store
    @Environment(SubscriptionStore.self) private var subscription
    @Environment(FirstRunPresentation.self) private var firstRun
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @Environment(\.scenePhase) private var scenePhase
    @State private var kind: WorkoutKind = .walkRun
    @State private var review: WorkoutRecord?
    @State private var discard = false
    @State private var discardFailed = false
    @State private var repeatSource: WorkoutRecord?
    @State private var ghost: RouteGhost?
    @State private var initializedChoice = false
    @State private var touchLocked = false
    @State private var optionsPresented = false
    @State private var discardAfterOptions = false
    @State private var keepScreening = false
    /// The prepared session ended because EleRun left the screen.
    @State private var preparesOnReturn = false
    private var matchingRepeatPlan: TrainingPlan? {
        guard let plan = repeatSource?.repeatPlan, plan.workoutKind == kind else { return nil }
        // A readiness concern stops interval sessions, repeats included.
        if plan.isInterval && store.preferences.intervalScreening?.concern == true { return nil }
        return plan
    }
    private var plan: TrainingPlan { matchingRepeatPlan ?? store.trainingPlan(at: .now, kind: kind) }

    init(repeating workout: WorkoutRecord? = nil, ghost: RouteGhost? = nil) {
        _ghost = State(initialValue: ghost)
        _repeatSource = State(initialValue: workout)
    }

    var body: some View {
        NavigationStack {
            workoutContent
                .background(RunStyle.canvas(scheme))
                .navigationTitle(touchLocked ? "Screen locked" : "Workout")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { workoutToolbar }
                .interactiveDismissDisabled(store.state.activeSession != nil)
                .sheet(item: $review, onDismiss: finishReview) {
                    WorkoutFinishFlow(record: $0, units: store.preferences.units, goAgain: prepareRepeat)
                }
                .sheet(isPresented: $optionsPresented, onDismiss: optionsDismissed) {
                    if let session = store.state.activeSession {
                        WorkoutOptionsSheet(session: session) { discardAfterOptions = true }
                    }
                }
                .confirmationDialog("Discard this workout?", isPresented: $discard, titleVisibility: .visible) {
                    Button("Discard workout", role: .destructive) {
                        if store.discardSession() { dismiss() }
                        else { discardFailed = true }
                    }
                    Button("Keep workout", role: .cancel) { }
                } message: { Text("This workout won’t be saved.") }
                .alert("Workout not discarded", isPresented: $discardFailed) {
                    Button("OK", role: .cancel) { }
                } message: { Text(store.errorMessage ?? "Your workout is still here. Please try again.") }
                .onAppear {
                    if !initializedChoice {
                        kind = repeatSource?.repeatPlan?.workoutKind ?? store.preferredWorkout
                        initializedChoice = true
                    }
                    if let session = store.state.activeSession { store.runtime.attach(to: session) }
                    else { store.runtime.prepareLiveSession(kind: kind) }
                }
                .onChange(of: kind) { _, kind in
                    if store.state.activeSession == nil { store.runtime.prepareLiveSession(kind: kind) }
                }
                .onChange(of: store.workoutOptions.mode) { _, _ in
                    if store.state.activeSession == nil { store.runtime.prepareLiveSession(kind: kind) }
                }
                .onDisappear { if store.state.activeSession == nil { store.runtime.endPreparedLiveSession() } }
                .onChange(of: scenePhase) { _, phase in
                    // Nothing runs in the background before Start.
                    guard store.state.activeSession == nil else { return }
                    if phase == .background { preparesOnReturn = store.runtime.endPreparedLiveSession() }
                    if phase == .active, preparesOnReturn { store.runtime.prepareLiveSession(kind: kind) }
                }
                .onChange(of: store.state.activeSession?.id) { _, _ in touchLocked = false }
        }.emberScreen()
    }

    @ViewBuilder private var workoutContent: some View {
        if touchLocked, let session = store.state.activeSession {
            WorkoutTouchLockView(session: session) { touchLocked = false }
        } else if let session = store.state.activeSession {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                ActiveWorkoutPanel(session: session, date: context.date)
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        WorkoutSessionControls(session: session, date: context.date,
                                               finish: { review = store.runtime.recordForReview() },
                                               options: { optionsPresented = true })
                            .padding(.horizontal, 20).padding(.top, 20).padding(.bottom, 12)
                            .background { CanvasBarBackground() }
                    }
                    .toolbar {
                        ToolbarItem(placement: .principal) {
                            WorkoutLiveTitle(session: session, date: context.date)
                        }
                    }
            }
        } else {
            let preview = plan
            let screening = showsScreening(for: preview)
            ScrollView {
                preparation(preview, screening: screening).padding(Space.x20)
                    .background(alignment: .top) { AmbientGlow() }
            }
            .scrollBounceBehavior(.basedOnSize)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if !store.safetyHold && !screening {
                    startButton.padding(.horizontal, Space.x20).padding(.vertical, Space.x12)
                        .background { CanvasBarBackground() }
                }
            }
        }
    }

    @ToolbarContentBuilder private var workoutToolbar: some ToolbarContent {
        if !touchLocked {
            ToolbarItem(placement: .topBarLeading) { AppBackButton() }
            if store.state.activeSession != nil {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { touchLocked = true } label: {
                        Label("Lock", systemImage: "lock")
                    }.accessibilityIdentifier("workout.lock")
                }
            }
        }
    }

    private func preparation(_ preview: TrainingPlan, screening: Bool) -> some View {
        VStack(alignment: .leading, spacing: Space.x16) {
            if store.safetyHold {
                Text("Your check-in includes warning symptoms. Pause exercise and seek medical advice before starting. If severe symptoms are happening now, call local emergency services.")
                    .foregroundStyle(RunStyle.accentText).emberCard()
            }
            if screening { intervalScreening }
            if !store.safetyHold { preparationHeader(preview) }
            Picker("Workout", selection: $kind.selectionFeedback()) {
                ForEach(WorkoutKind.allCases) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented).accessibilityIdentifier("workout.kind")
            if let source = repeatSource, matchingRepeatPlan == nil {
                Text(source.repeatPlan == nil
                     ? "No saved intervals. Choose a new workout. Your earlier entries stay unchanged."
                     : "Using your current plan. Your saved workout stays unchanged.")
                    .font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
            }
            if !store.safetyHold {
                VStack(alignment: .leading, spacing: Space.x12) {
                    SessionPreview(phases: preview.phases)
                    Divider()
                    Text(TodayPhaseSummary.coloredText(preview.phases))
                        .font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
                    let memory = CoachMemory(plan: preview, history: store.state.workouts,
                                             before: .now, isDemo: store.state.isDemo)
                    if memory.approach == .returning, !store.safetyHold {
                        CoachNote(moment: .returning)
                    } else if let reminder = memory.reminder {
                        Label(reminder, systemImage: "clock.arrow.circlepath")
                            .font(RunType.footnote).foregroundStyle(RunStyle.primaryText)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("coach.lastSession")
                    }
                    if matchingRepeatPlan == nil {
                        SessionCoachingNote(coaching: SessionCoaching(preview, state: store.state))
                    } else {
                        Text(preview.reason).font(RunType.subheadline).foregroundStyle(RunStyle.secondaryText)
                    }
                }.emberCard(accentTop: true)
            }
            if let ghost, ghost.id == repeatSource?.id, !store.safetyHold {
                VStack(alignment: .leading, spacing: Space.x8) {
                    Label("Ghost runner", systemImage: "figure.run").font(RunType.headline)
                    if matchingRepeatPlan == nil {
                        Text("Select the original workout to compare. Other workouts start without Ghost.")
                    } else if store.workoutOptions.mode != .outdoor {
                        Text("Select Outdoor GPS below to compare. Indoor starts without Ghost.")
                    } else {
                        CoachNote(moment: .ghost)
                        Text("Start at the same place and follow the same direction. The time gap appears after \(store.preferences.units.courseDistance(0.035)) when both routes match.")
                    }
                    Button { self.ghost = nil } label: { Text("Remove Ghost").minimumTapTarget() }.frame(minHeight: 44)
                }.font(RunType.subheadline).emberCard()
            }
            recordingOptions
            if !store.safetyHold {
                // Keep the optional readiness check before Start in reading and scroll order.
                if screening { startButton }
                if !screening, repeatSource == nil, !store.needsProfileSetup {
                    SendWorkoutToWatch(plan: preview)
                }
                if repeatSource == nil, let last = store.workouts.first {
                    Button { prepareRepeat(last) } label: {
                        Label("Go again · last workout", systemImage: "arrow.clockwise")
                            .font(RunType.headline).frame(maxWidth: .infinity, minHeight: 46)
                    }.accessibilityIdentifier("workout.goAgain")
                }
            }
        }
    }

    private func preparationHeader(_ preview: TrainingPlan) -> some View {
        VStack(alignment: .leading, spacing: Space.x8) {
            Text(matchingRepeatPlan == nil ? "Today’s plan" : "Go again · saved separately")
                .font(RunType.footnote).foregroundStyle(RunStyle.accentText)
            Text(WorkoutKind.displayName(preview.title)).font(RunType.largeTitle)
                .accessibilityAddTraits(.isHeader)
            TimelineView(.everyMinute) { context in
                let end = context.date.addingTimeInterval(preview.totalSeconds)
                Label("\(preview.minutes) min · Finish around \(end.formatted(date: .omitted, time: .shortened))",
                      systemImage: "clock")
                    .font(RunType.subheadline).foregroundStyle(RunStyle.primaryText)
            }
        }
    }

    @ViewBuilder private var startButton: some View {
        if store.state.isDemo, !subscription.hasAccess {
            Button("Set up your own plan to start", action: setUp)
                .buttonStyle(ClimbButtonStyle()).accessibilityIdentifier("workout.setUp")
        } else { ownStartButton }
    }
    private var ownStartButton: some View {
        let outdoor = store.workoutOptions.mode == .outdoor
        let title = matchingRepeatPlan != nil && outdoor && ghost != nil ? "Start with Ghost"
            : matchingRepeatPlan != nil ? "Start same workout again"
            : outdoor ? "Start outdoor workout" : "Start indoor workout"
        return Button(action: startWorkout) {
            Label(title, systemImage: "play.fill")
        }.buttonStyle(ClimbButtonStyle()).accessibilityIdentifier("workout.start")
    }

    private var recordingOptions: some View {
        let options = store.workoutOptions
        return VStack(alignment: .leading, spacing: Space.x12) {
            Text("Recording").font(RunType.headline)
            Picker("Recording", selection: option(\.mode).selectionFeedback()) {
                ForEach(RecordingMode.allCases) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented)
            Text(options.mode == .outdoor ? "GPS tracks distance. You can stop anytime."
                                          : "Timer only. Enter distance at the end. You can stop anytime.")
                .font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
            Divider()
            Toggle(isOn: option(\.voice)) {
                Label(options.voice ? "Voice · \(options.selectedCoach.workoutTitle)" : "Voice coaching",
                      systemImage: options.voice ? "speaker.wave.2" : "speaker.slash")
            }.accessibilityIdentifier("workout.setup.voice")
            if options.mode == .outdoor {
                Toggle(isOn: option(\.autoPause)) {
                    Label("Auto-pause", systemImage: "pause.circle")
                }.accessibilityIdentifier("workout.setup.autoPause")
                if options.autoPause {
                    Text("Requires motion access. Carry your phone.")
                        .font(RunType.caption).foregroundStyle(RunStyle.secondaryText)
                }
            }
            if #available(iOS 26, *) {
                LiveWorkoutAccessPrompt(mode: options.mode)
            } else if options.mode == .indoor {
                Button { Task { await store.runtime.prepareBackgroundCoaching() } } label: {
                    Text("Allow locked-screen coaching (optional)").minimumTapTarget()
                }.font(.subheadline)
                Text("You can start without this. Keep the app open if needed.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Divider()
            NavigationLink { WorkoutSettingsView() } label: {
                HStack {
                    Label("Workout & coaching options", systemImage: "slider.horizontal.3")
                    Spacer()
                    Image(systemName: "chevron.forward").font(.caption.bold()).accessibilityHidden(true)
                }.font(RunType.subheadline).frame(minHeight: 44).contentShape(Rectangle())
            }.foregroundStyle(RunStyle.accentText)
        }.toggleStyle(.switch).emberCard()
    }

    private func option<Value>(_ keyPath: WritableKeyPath<WorkoutOptions, Value>) -> Binding<Value> {
        Binding(get: { store.workoutOptions[keyPath: keyPath] }, set: { value in
            var preferences = store.preferences
            var options = store.workoutOptions
            options[keyPath: keyPath] = value
            preferences.workoutOptions = options
            store.setPreferences(preferences)
        })
    }

    /// The Cooper test's optional questions, before the first interval session, and while an
    /// answer has stopped interval sessions (so it can be changed after medical advice).
    private func showsScreening(for plan: TrainingPlan) -> Bool {
        guard matchingRepeatPlan == nil else { return false }
        let screening = store.preferences.intervalScreening
        return keepScreening || (plan.isInterval && screening == nil)
            || (screening?.concern == true && plan.cardioPhase.map { $0 != .build } == true)
    }
    private var intervalScreening: some View {
        FieldTestReadinessView(chestConcern: screeningAnswer(\.chest), faintingConcern: screeningAnswer(\.fainting),
                               medicalConcern: screeningAnswer(\.medical),
                               concernText: "Interval sessions are off. Get medical advice before hard exercise; for severe symptoms now, seek urgent help.",
                               expanded: store.preferences.intervalScreening?.concern == true)
    }
    private func screeningAnswer(_ answer: WritableKeyPath<IntervalScreening, Bool>) -> Binding<Bool> {
        Binding(get: { store.preferences.intervalScreening?[keyPath: answer] ?? false }, set: { value in
            keepScreening = true
            var preferences = store.preferences
            var screening = preferences.intervalScreening ?? IntervalScreening(date: .now)
            screening[keyPath: answer] = value
            screening.date = .now
            preferences.intervalScreening = screening
            store.setPreferences(preferences)
        })
    }

    private func prepareRepeat(_ workout: WorkoutRecord) {
        repeatSource = workout
        kind = workout.repeatPlan?.workoutKind ?? store.preferredWorkout
    }

    private func finishReview() {
        if store.state.activeSession == nil && repeatSource == nil { dismiss() }
    }

    /// The sample shows the plan; doing it takes a profile, then the subscription.
    private func setUp() {
        dismiss()
        firstRun.present(.about, store: store)
    }

    private func startWorkout() {
        // The subscription ended since the app was last opened: the paywall takes over.
        guard subscription.hasAccess else { dismiss(); subscription.lock(); return }
        // Commit a fresh timer immediately. Optional permissions never gate Start.
        let started: Bool
        if let source = repeatSource, matchingRepeatPlan != nil {
            started = store.repeatSession(source)
        } else {
            if plan.isInterval && store.preferences.intervalScreening == nil {
                // Shown once, before the first interval session; unanswered counts as no.
                var preferences = store.preferences
                preferences.intervalScreening = IntervalScreening(date: .now)
                store.setPreferences(preferences)
            }
            started = store.beginSession(kind)
        }
        if started {
            if let ghost, ghost.id == repeatSource?.id, matchingRepeatPlan != nil,
               let session = store.state.activeSession, session.options?.mode == .outdoor {
                store.runtime.compare(with: ghost, session: session)
            }
            ghost = nil
            repeatSource = nil
        }
    }

    private func optionsDismissed() {
        if discardAfterOptions {
            discardAfterOptions = false
            discard = true
        }
    }
}

struct WorkoutSessionControls: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    let session: ActiveSession
    let date: Date
    let finish: () -> Void
    let options: () -> Void

    var body: some View {
        let completed = session.elapsed(at: date) >= session.totalSeconds
        return VStack(spacing: 12) {
            if store.safetyHold {
                Text("Warning symptoms are recorded. Hold off on resuming and seek medical advice.")
                    .font(.callout).foregroundStyle(RunStyle.accentText)
            }
            HStack(alignment: .top, spacing: 12) {
                if completed {
                    Color.clear.frame(maxWidth: .infinity).accessibilityHidden(true)
                } else {
                    WorkoutEndControl(finish: finish).frame(maxWidth: .infinity)
                }
                primaryControl(completed: completed)
                circleButton(title: "Options", symbol: "slider.horizontal.3", accent: false,
                             identifier: "workout.options", action: options)
            }.fixedSize(horizontal: false, vertical: true)
                .dynamicTypeSize(...DynamicTypeSize.accessibility1) // “Resume” still fits under its button.
        }
    }

    @ViewBuilder private func primaryControl(completed: Bool) -> some View {
        if completed {
            circleButton(title: "Finish", symbol: "checkmark", accent: true,
                         identifier: "workout.finish", action: finish)
        } else {
            circleButton(title: session.isPaused ? "Resume" : "Pause",
                         symbol: session.isPaused ? "play.fill" : "pause.fill", accent: true,
                         identifier: "workout.pause", action: { store.togglePause() })
                .disabled(store.safetyHold && session.isPaused)
                .opacity(store.safetyHold && session.isPaused ? 0.35 : 1)
        }
    }

    private func circleButton(title: String, symbol: String, accent: Bool,
                              identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: Space.x8) {
                Image(systemName: symbol).font(.title2.weight(.semibold))
                    .foregroundStyle(accent ? RunStyle.actionLabel : RunStyle.primaryText)
                    .frame(width: accent ? 84 : 64, height: accent ? 84 : 64)
                    .background(accent ? RunStyle.orange : RunStyle.elevated, in: Circle())
                    .overlay { Circle().strokeBorder(accent ? .clear : RunStyle.hairline(scheme), lineWidth: 1) }
                    .shadow(color: accent && !(store.safetyHold && session.isPaused) ? RunStyle.orange.opacity(0.35) : .clear, radius: 24, y: 8)
                    .frame(height: 84)
                    .accessibilityHidden(true)
                Text(title).font(RunType.caption).foregroundStyle(RunStyle.primaryText)
            }.frame(maxWidth: .infinity).contentShape(Rectangle())
        }.buttonStyle(.feedbackPlain).accessibilityLabel(title).accessibilityIdentifier(identifier)
    }
}

struct WorkoutEndControl: View {
    @Environment(\.colorScheme) private var scheme
    let finish: () -> Void
    @State private var endStartedAt: Date?
    private static let holdDuration: TimeInterval = 1.2

    var body: some View {
        VStack(spacing: Space.x8) {
            ZStack {
                Circle().fill(RunStyle.elevated)
                Circle().strokeBorder(RunStyle.hairline(scheme), lineWidth: 1)
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(RunStyle.primaryText).frame(width: 18, height: 18)
                holdRing
            }.frame(width: 64, height: 64).frame(height: 84)
                .accessibilityHidden(true)
            Text("Hold to end").font(RunType.caption).foregroundStyle(RunStyle.primaryText)
        }
        .contentShape(Rectangle())
        .onLongPressGesture(minimumDuration: Self.holdDuration, maximumDistance: 30,
                            perform: {
                                AppHaptics.holdSucceeded()
                                finish()
                            }, onPressingChanged: updateEndPress)
        .accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton)
        .accessibilityLabel("End workout").accessibilityHint("Hold to end")
        .accessibilityAction { finish() }.accessibilityIdentifier("workout.finish")
        .onDisappear { endStartedAt = nil }
    }

    private var holdRing: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: endStartedAt == nil)) { context in
            let elapsed = endStartedAt.map { max(0, context.date.timeIntervalSince($0)) } ?? 0
            let progress = CGFloat(min(1, elapsed / Self.holdDuration))
            Circle().trim(from: 0, to: progress)
                .stroke(RunStyle.primaryText, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90)).padding(2)
        }.allowsHitTesting(false).accessibilityHidden(true)
    }

    private func updateEndPress(_ isPressing: Bool) {
        if isPressing {
            guard endStartedAt == nil else { return }
            endStartedAt = .now
            AppHaptics.holdStarted()
        } else {
            endStartedAt = nil
        }
    }
}
