import SwiftUI

struct WorkoutFlowView: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @State private var kind: WorkoutKind = .walkRun
    @State private var review: WorkoutRecord?
    @State private var discard = false
    @State private var discardFailed = false
    @State private var repeatSource: WorkoutRecord?
    @State private var initializedChoice = false
    @State private var touchLocked = false
    @State private var optionsPresented = false
    @State private var discardAfterOptions = false
    @State private var keepScreening = false
    private var matchingRepeatPlan: TrainingPlan? {
        guard let plan = repeatSource?.repeatPlan, plan.workoutKind == kind else { return nil }
        // A readiness concern stops interval sessions, repeats included.
        if plan.isInterval && store.preferences.intervalScreening?.concern == true { return nil }
        return plan
    }
    private var plan: TrainingPlan { matchingRepeatPlan ?? store.trainingPlan(at: .now, kind: kind) }

    init(repeating workout: WorkoutRecord? = nil) {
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
            ScrollView { preparation.padding(20) }.scrollBounceBehavior(.basedOnSize)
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

    private var preparation: some View {
        VStack(alignment: .leading, spacing: 24) {
            Text(repeatSource == nil ? "Ready?" : "Go again.").font(RunType.largeTitle)
            Text(repeatSource == nil ? "Walk or jog at your own pace." : "New workout. Saved separately.")
                .foregroundStyle(.secondary)
            Picker("Workout", selection: $kind.selectionFeedback()) {
                ForEach(WorkoutKind.allCases) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented).accessibilityIdentifier("workout.kind")
            if repeatSource != nil && repeatSource?.repeatPlan == nil {
                Text("No saved intervals. Choose a new workout; earlier entries stay unchanged.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            planOverview
            if showsScreening { intervalScreening }
            recordingOptions
            if store.safetyHold {
                Text("Your check-in includes warning symptoms. Pause exercise and seek medical advice before starting. If severe symptoms are happening now, call local emergency services.").foregroundStyle(RunStyle.orange)
            } else {
                PrimaryButton(title: matchingRepeatPlan == nil
                              ? "Start \(store.workoutOptions.mode == .outdoor ? "outdoor workout" : "indoor workout")"
                              : "Start same workout again", action: startWorkout)
                    .accessibilityIdentifier("workout.start")
                if repeatSource == nil, let last = store.workouts.first {
                    Button { prepareRepeat(last) } label: {
                        Label("Go again · last workout", systemImage: "arrow.clockwise")
                            .font(.headline).frame(maxWidth: .infinity, minHeight: 46)
                    }.accessibilityIdentifier("workout.goAgain")
                }
            }
        }
    }
    private var recordingOptions: some View {
        VStack(alignment: .leading, spacing: 16) {
            Picker("Recording", selection: Binding(get: { store.workoutOptions.mode }, set: { mode in
                var preferences = store.preferences
                var options = store.workoutOptions
                options.mode = mode
                preferences.workoutOptions = options
                store.setPreferences(preferences)
            }).selectionFeedback()) {
                ForEach(RecordingMode.allCases) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented)
            Label(store.workoutOptions.voice ? "Voice coaching on" : "Visual cues only", systemImage: store.workoutOptions.voice ? "speaker.wave.2" : "speaker.slash")
                .font(.subheadline.weight(.semibold))
            Text(store.workoutOptions.mode == .outdoor
                 ? "GPS tracks distance. Auto-pause when you stop."
                 : "Timer only. Enter distance at the end.")
                .font(.caption).foregroundStyle(.secondary)
            if #available(iOS 26, *) {
                LiveWorkoutAccessPrompt(mode: store.workoutOptions.mode)
            } else if store.workoutOptions.mode == .indoor {
                Button("Allow locked-screen coaching (optional)") {
                    Task { await store.runtime.prepareBackgroundCoaching() }
                }.font(.subheadline)
                Text("You can start without this. Keep the app open if needed.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            NavigationLink { WorkoutSettingsView() } label: { Label("Workout & coaching options", systemImage: "slider.horizontal.3") }
                .font(.subheadline)
        }.runCard()
    }
    private var planOverview: some View {
        VStack(alignment: .leading, spacing: 16) {
            Eyebrow(text: "\(plan.minutes) minutes · \(matchingRepeatPlan == nil ? "today's plan" : "same saved structure")")
            Text(WorkoutKind.displayName(plan.title)).font(RunType.headline)
            IntervalBar(phases: plan.phases, height: 28)
            Text(TodayPhaseSummary.text(plan.phases)).font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
            Text(plan.reason).font(.subheadline).foregroundStyle(.secondary)
            Text("Includes warm-up and cool-down. You can stop anytime.")
                .font(.caption).foregroundStyle(.secondary)
        }.runCard()
    }
    /// The Cooper test's optional questions, before the first interval session, and while an
    /// answer has stopped interval sessions (so it can be changed after medical advice).
    private var showsScreening: Bool {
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

    private func startWorkout() {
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
        if started { repeatSource = nil }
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
