import SwiftUI
import UIKit

struct FieldTestFlowView: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var runtime: FieldTestRuntime
    @State private var showStartIssue = false
    @State private var validation: String?
    @State private var testProfile: RunnerProfile?
    @State private var showProfile = false
    @State private var confirmDiscard = false
    @State private var previousIdleSetting: Bool?
    let kind: FieldTestKind

    init(kind: FieldTestKind) {
        self.kind = kind
        _runtime = State(initialValue: FieldTestRuntime(kind: kind))
    }
    var body: some View {
        NavigationStack {
            content
                .navigationTitle(runtime.phase == .ready ? "" : kind.title(units: store.preferences.units))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close", action: close) } }
                .interactiveDismissDisabled(runtime.phase != .ready)
                .sheet(isPresented: $showProfile) { ProfileEditor(startFresh: store.state.isDemo) }
                .alert("Discard this attempt?", isPresented: $confirmDiscard) {
                    Button("Discard", role: .destructive) { runtime.cleanup(); dismiss() }
                    Button("Keep open", role: .cancel) { }
                } message: { Text("An unfinished test does not create a fitness result.") }
                .onChange(of: runtime.phase) { _, phase in phaseChanged(phase) }
                .onChange(of: scenePhase) { _, phase in sceneChanged(phase) }
                .onDisappear { runtime.cleanup(); restoreIdleTimer() }
        }
    }
    @ViewBuilder private var content: some View {
        switch runtime.phase {
        case .ready: preparation
        case .running: running
        case .finished:
            if let testProfile {
                FieldTestReviewView(kind: kind, runtime: runtime, profile: testProfile)
            }
        case .aborted: interrupted
        }
    }
    private var preparation: some View {
        VStack(spacing: 32) {
            Spacer(minLength: 24)
            Text("Start Test").font(.largeTitle.bold())
                .accessibilityAddTraits(.isHeader)
            PrimaryButton(title: "Start", action: start)
                .accessibilityIdentifier("fitnessTest.start")
            Spacer(minLength: 24)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemGroupedBackground))
        .accessibilityIdentifier("fitnessTest.launch")
        .alert("Can’t start test", isPresented: $showStartIssue) {
            if store.state.isDemo || profileWeightIssue != nil {
                Button("Edit profile") { showProfile = true }
            }
            Button("OK", role: .cancel) { }
        } message: { Text(validation ?? "Please try again.") }
    }
    private var profileWeightIssue: String? {
        guard store.profile.weightKG.isFinite, (25...300).contains(store.profile.weightKG) else {
            return "Check your saved profile weight before starting."
        }
        return nil
    }
    private var startBlocker: String? {
        if store.state.isDemo { return "Set up your own profile before testing. Don’t use sample measurements." }
        if store.safetyHold { return "Your check-in includes warning symptoms. Do not start a fitness test. Seek medical advice; for severe symptoms now, contact local emergency services." }
        if store.state.activeSession != nil { return "Finish or discard your current workout before starting a fitness test." }
        return nil
    }
    private var running: some View {
        ScrollView {
            VStack(spacing: 24) {
                Label(kind.method, systemImage: kind.symbol).font(.headline).foregroundStyle(RunStyle.orange)
                Image(systemName: kind.symbol).font(.system(size: 64)).foregroundStyle(RunStyle.orange).padding(.top, 20)
                Text(runtime.timeLabel).font(.system(size: 64, weight: .semibold, design: .rounded)).monospacedDigit()
                    .contentTransition(.numericText()).accessibilityIdentifier("fitnessTest.timer")
                Text(kind == .cooper ? "Time remaining · ends at 12:00" : "Continuous time · \(kind.courseDistance(units: store.preferences.units))").font(.subheadline).foregroundStyle(.secondary)
                if kind == .cooper {
                    ProgressView(value: min(1, runtime.elapsed / 720)).tint(RunStyle.orange)
                    Text("Your helper should note your measured distance exactly when the timer ends. The phone will vibrate.")
                } else {
                    Text("\(kind == .rockport ? "Walk" : "Jog") to the end marker of \(kind.courseDistance(units: store.preferences.units)). Tap below at the marker, then measure your finish pulse immediately.")
                    PrimaryButton(title: "Finish course") { runtime.finishMile() }
                        .accessibilityIdentifier("fitnessTest.finishMile")
                }
                Button("Stop test — no result", role: .destructive) {
                    runtime.abort("Test stopped. No estimate saved.")
                }.frame(minHeight: 48)
            }.multilineTextAlignment(.center).padding(24)
        }
    }
    private var interrupted: some View {
        ContentUnavailableView {
            Label("Test stopped", systemImage: "stop.circle")
        } description: {
            Text(runtime.interruption ?? "No fitness estimate was created.")
        } actions: {
            Button("Back to Fitness check") { dismiss() }.buttonStyle(.feedbackProminent).tint(RunStyle.orange)
        }
    }
    private func start() {
        guard runtime.phase == .ready else { return }
        if let issue = startBlocker ?? profileWeightIssue {
            validation = issue
            showStartIssue = true
            return
        }
        validation = nil
        testProfile = store.profile
        runtime.prepareGPS(false)
        previousIdleSetting = UIApplication.shared.isIdleTimerDisabled
        UIApplication.shared.isIdleTimerDisabled = true
        runtime.start()
    }
    private func phaseChanged(_ phase: FieldTestRuntime.Phase) {
        if phase == .finished {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
        if phase == .finished || phase == .aborted { restoreIdleTimer() }
    }
    private func restoreIdleTimer() {
        if let previousIdleSetting {
            UIApplication.shared.isIdleTimerDisabled = previousIdleSetting
            self.previousIdleSetting = nil
        }
    }
    private func sceneChanged(_ phase: ScenePhase) {
        if phase == .background {
            runtime.abort("The app closed or phone locked. Test canceled; no estimate saved.")
            runtime.gps.stop()
        }
    }
    private func close() {
        if runtime.phase == .running || runtime.phase == .finished { confirmDiscard = true }
        else { dismiss() }
    }
}
