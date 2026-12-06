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
    private var matchingRepeatPlan: TrainingPlan? {
        guard let plan = repeatSource?.repeatPlan, plan.workoutKind == kind else { return nil }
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
                .safeAreaInset(edge: .bottom) {
                    if !touchLocked, store.state.activeSession != nil {
                        sessionActions.padding(.horizontal, 20).padding(.top, 20).padding(.bottom, 12)
                            .background(.ultraThinMaterial)
                            .overlay(alignment: .top) { Divider() }
                    }
                }
                .navigationTitle(touchLocked ? "Screen locked" : "Workout")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { workoutToolbar }
                .interactiveDismissDisabled(store.state.activeSession != nil)
                .sheet(item: $review, onDismiss: finishReview) {
                    WorkoutEditor(record: $0, units: store.preferences.units, endingSession: true,
                                  goAgain: prepareRepeat)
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
                }
                .onChange(of: store.state.activeSession?.id) { _, _ in touchLocked = false }
        }
    }

    @ViewBuilder private var workoutContent: some View {
        if touchLocked, let session = store.state.activeSession {
            WorkoutTouchLockView(session: session) { touchLocked = false }
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    if let session = store.state.activeSession {
                        WorkoutQuickControls(session: session)
                        ActiveWorkoutPanel(session: session)
                        sessionSecondaryActions
                    } else { preparation }
                }.padding(20)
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

    private var preparation: some View {
        VStack(alignment: .leading, spacing: 24) {
            Image(systemName: "figure.run.circle").font(.system(size: 70)).foregroundStyle(RunStyle.orange)
            Text(repeatSource == nil ? "Ready?" : "Go again.").font(.largeTitle.bold())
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
            if store.workoutOptions.mode == .indoor {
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
            Text(WorkoutKind.displayName(plan.title)).font(.headline)
            PlanTimeline(phases: plan.phases)
            Text(plan.reason).font(.subheadline).foregroundStyle(.secondary)
            Text("Includes warm-up and cool-down. You can stop anytime.")
                .font(.caption).foregroundStyle(.secondary)
        }.runCard()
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
            started = store.beginSession(kind)
        }
        if started { repeatSource = nil }
    }

    private var sessionActions: some View {
        VStack(spacing: 12) {
            if store.safetyHold {
                Text("Warning symptoms are recorded. Hold off on resuming and seek medical advice.").font(.callout).foregroundStyle(RunStyle.orange)
            }
            HStack(spacing: 12) {
                if let session = store.state.activeSession, session.elapsed(at: .now) < session.totalSeconds {
                    PrimaryButton(title: session.isPaused ? "Resume" : "Pause", minimumHeight: 68) { store.togglePause() }
                        .disabled(store.safetyHold && session.isPaused)
                        .accessibilityIdentifier("workout.pause")
                }
                Button { review = store.runtime.recordForReview() } label: {
                    Text("Finish").font(.title3.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 68)
                        .foregroundStyle(RunStyle.canvas(scheme))
                        .background(Color.primary, in: Capsule())
                        .overlay(Capsule().strokeBorder(RunStyle.hairline(scheme), lineWidth: 1))
                }.buttonStyle(.feedbackPlain).accessibilityIdentifier("workout.finish")
            }
        }
    }
    private var sessionSecondaryActions: some View {
        VStack(spacing: 12) {
            Button("Discard workout", role: .destructive) { discard = true }
                .font(.subheadline).frame(minHeight: 44)
            Text("Closing keeps the workout running or paused.")
                .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }.frame(maxWidth: .infinity)
    }
}
