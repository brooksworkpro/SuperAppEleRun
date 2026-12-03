import SwiftUI

struct WorkoutFlowView: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @State private var kind: WorkoutKind = .walkRun
    @State private var review: WorkoutRecord?
    @State private var discard = false
    private var plan: TrainingPlan { store.trainingPlan(at: .now, kind: kind) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    if let session = store.state.activeSession {
                        ActiveWorkoutPanel(session: session)
                        sessionActions
                    } else { preparation }
                }.padding(24)
            }.background(RunStyle.canvas(scheme))
                .navigationTitle(store.state.activeSession == nil ? "Your next step" : "Your workout")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
                .interactiveDismissDisabled(store.state.activeSession != nil)
                .sheet(item: $review, onDismiss: { if store.state.activeSession == nil { dismiss() } }) {
                    WorkoutEditor(record: $0, units: store.preferences.units, endingSession: true)
                }
                .confirmationDialog("Discard this workout?", isPresented: $discard, titleVisibility: .visible) {
                    Button("Discard workout", role: .destructive) { store.discardSession(); dismiss() }
                    Button("Keep workout", role: .cancel) { }
                } message: { Text("This workout and its recorded route will not be added to your journal.") }
                .onAppear {
                    kind = store.preferredWorkout
                    if let session = store.state.activeSession { store.runtime.attach(to: session) }
                }
        }
    }
    private var preparation: some View {
        VStack(alignment: .leading, spacing: 24) {
            Image(systemName: "figure.run.circle").font(.system(size: 70)).foregroundStyle(RunStyle.orange)
            Text("Show up for\nyour future self.").font(.largeTitle.bold())
            Text("A little movement, at a pace that feels right for you.").foregroundStyle(.secondary)
            Picker("Workout", selection: $kind.selectionFeedback()) {
                ForEach(WorkoutKind.allCases) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented)
            planOverview
            recordingOptions
            if store.safetyHold {
                Text("Your check-in includes warning symptoms. Pause exercise and seek medical advice before starting. If severe symptoms are happening now, call local emergency services.").foregroundStyle(RunStyle.orange)
            } else {
                PrimaryButton(title: "Start \(store.workoutOptions.mode == .outdoor ? "outdoor workout" : "indoor workout")") {
                    // Commit the core timer immediately. Optional permissions never gate Start.
                    _ = store.beginSession(kind)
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
                 ? "GPS estimates route and distance. Auto-pause uses motion and confirmed no-step data, with a short stop grace period and automatic movement resume. GPS is not required to pause; carry your iPhone."
                 : "GPS stays off. Enter treadmill miles or kilometers at the end. Carry your iPhone for auto-pause. On iOS 26+, allow workout access for locked-screen coaching; no workout is exported until you choose to export it.")
                .font(.caption).foregroundStyle(.secondary)
            if store.workoutOptions.mode == .indoor {
                Button("Allow locked-screen coaching (optional)") {
                    Task { await store.runtime.prepareBackgroundCoaching() }
                }.font(.subheadline)
                Text("You can start without this permission. Keep EleRun open for indoor cues if workout access is unavailable.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            NavigationLink { WorkoutSettingsView() } label: { Label("Workout & coaching options", systemImage: "slider.horizontal.3") }
                .font(.subheadline)
        }.runCard()
    }
    private var planOverview: some View {
        VStack(alignment: .leading, spacing: 16) {
            Eyebrow(text: "\(plan.minutes) minutes · today's plan")
            Text(plan.title).font(.headline)
            PlanTimeline(phases: plan.phases)
            Text(plan.reason).font(.subheadline).foregroundStyle(.secondary)
            Text("Includes 5-minute warm-up and cool-down walks. Adapts after each saved workout and check-in; not a medical prescription. You can stop or walk at any time.")
                .font(.caption).foregroundStyle(.secondary)
        }.runCard()
    }
    private var sessionActions: some View {
        VStack(spacing: 16) {
            if store.safetyHold {
                Text("Warning symptoms are recorded. Hold off on resuming and seek medical advice.").font(.callout).foregroundStyle(RunStyle.orange)
            } else if let session = store.state.activeSession, session.elapsed(at: .now) < session.totalSeconds {
                PrimaryButton(title: session.isPaused ? "Resume workout" : "Pause workout") { store.togglePause() }
            }
            Button("End Workout") { review = store.runtime.recordForReview() }
                .font(.headline).frame(maxWidth: .infinity, minHeight: 46)
            Button("Discard workout", role: .destructive) { discard = true }.font(.caption)
            Text("Close keeps this session running or paused as shown. If recording is interrupted by a restart, it restores paused at its last checkpoint.")
                .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
    }
}
