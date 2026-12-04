import SwiftUI
import UIKit

struct FieldTestFlowView: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @State private var runtime: FieldTestRuntime
    @State private var showStartIssue = false
    @State private var validation: String?
    @State private var testProfile: RunnerProfile?
    @State private var showProfile = false
    @State private var confirmDiscard = false
    @State private var resultApplied = false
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
                .toolbar { ToolbarItem(placement: .topBarLeading) { AppBackButton(action: close) } }
                .interactiveDismissDisabled(runtime.phase != .ready && !resultApplied)
                .sheet(isPresented: $showProfile) { ProfileEditor(startFresh: store.state.isDemo) }
                .alert("Discard this attempt?", isPresented: $confirmDiscard) {
                    Button("Discard", role: .destructive) { runtime.cleanup(); dismiss() }
                    Button("Keep open", role: .cancel) { }
                } message: { Text("An unfinished test does not create a fitness result.") }
                .alert("Can’t start test", isPresented: $showStartIssue) { startIssueActions } message: {
                    Text(validation ?? "Please try again.")
                }
                .onChange(of: runtime.phase) { _, phase in phaseChanged(phase) }
                .onChange(of: scenePhase) { _, phase in sceneChanged(phase) }
                .onDisappear { runtime.cleanup(); restoreIdleTimer() }
        }
    }
    @ViewBuilder private var content: some View {
        switch runtime.phase {
        case .ready: preparation
        case .locating, .running: tracking
        case .finished:
            if let testProfile {
                FieldTestReviewView(kind: kind, runtime: runtime, profile: testProfile, resultApplied: $resultApplied)
            }
        case .aborted: interrupted
        }
    }
    private var preparation: some View {
        VStack(spacing: 32) {
            Spacer(minLength: 24)
            Text("Start Test").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
            PrimaryButton(title: "Start", action: start).accessibilityIdentifier("fitnessTest.start")
            Spacer(minLength: 24)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemGroupedBackground))
        .accessibilityIdentifier("fitnessTest.launch")
    }
    @ViewBuilder private var startIssueActions: some View {
        if store.state.isDemo || profileWeightIssue != nil {
            Button("Edit profile") { showProfile = true }
        }
        Button("OK", role: .cancel) { }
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
    private var tracking: some View {
        ScrollView {
            VStack(spacing: 28) {
                trackingStatus
                timeProgress
                distanceProgress
                Button("Stop test — no result", role: .destructive) {
                    runtime.abort("Test stopped. No estimate saved.")
                }.frame(minHeight: 48)
            }.multilineTextAlignment(.center).padding(24)
        }.background(Color(.systemGroupedBackground))
    }
    private var trackingStatus: some View {
        VStack(spacing: 12) {
            Image(systemName: kind.symbol).font(.system(size: 48)).foregroundStyle(RunStyle.orange)
            if runtime.phase == .locating {
                ProgressView().tint(RunStyle.orange)
                Text("Finding GPS…").font(.headline)
            } else {
                Label(runtime.hasAccurateFix ? "GPS tracking" : "Waiting for GPS", systemImage: "location.fill")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
        }.padding(.top, 16)
    }
    private var timeProgress: some View {
        VStack(spacing: 10) {
            Text(runtime.phase == .locating ? "—:—" : runtime.timeLabel)
                .font(.system(size: 64, weight: .semibold, design: .rounded)).monospacedDigit()
                .contentTransition(.numericText()).accessibilityIdentifier("fitnessTest.timer")
            Text(kind == .cooper ? "Time remaining" : "Elapsed time").font(.subheadline).foregroundStyle(.secondary)
            if kind == .cooper {
                Text("Elapsed \(runtime.elapsedLabel)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            ProgressView(value: runtime.progress).tint(RunStyle.orange)
                .accessibilityLabel("Test progress")
        }
    }
    private var distanceProgress: some View {
        VStack(spacing: 8) {
            Text(runtime.phase == .locating ? "—" : liveDistanceLabel)
                .font(.system(size: 38, weight: .semibold, design: .rounded)).monospacedDigit()
                .accessibilityIdentifier("fitnessTest.liveDistance")
            Text(kind == .cooper ? "GPS distance" : "GPS distance · goal 1 mile")
                .font(.subheadline).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity).padding(24).background(.background, in: RoundedRectangle(cornerRadius: 24))
    }
    private var liveDistanceLabel: String {
        let units = store.preferences.units
        let value = units.distanceValue(runtime.gpsMeters / 1000)
        return value.formatted(.number.precision(.fractionLength(2))) + " " + units.distanceSymbol
    }
    private var interrupted: some View {
        ContentUnavailableView {
            Label("Test stopped", systemImage: "stop.circle")
        } description: {
            Text(runtime.interruption ?? "No fitness estimate was created.")
        } actions: {
            if runtime.needsLocationSettings {
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
            }
            Button("Try again", action: start).buttonStyle(.feedbackProminent).tint(RunStyle.orange)
        }
    }
    private func start() {
        guard runtime.phase == .ready || runtime.phase == .aborted else { return }
        if let issue = startBlocker ?? profileWeightIssue {
            validation = issue
            showStartIssue = true
            return
        }
        validation = nil
        testProfile = store.profile
        previousIdleSetting = UIApplication.shared.isIdleTimerDisabled
        UIApplication.shared.isIdleTimerDisabled = true
        runtime.start()
        if runtime.phase == .aborted { restoreIdleTimer() }
    }
    private func phaseChanged(_ phase: FieldTestRuntime.Phase) {
        if phase == .running { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
        if phase == .finished { UINotificationFeedbackGenerator().notificationOccurred(.success) }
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
        }
    }
    private func close() {
        if !resultApplied && (runtime.phase == .running || runtime.phase == .finished) { confirmDiscard = true }
        else { dismiss() }
    }
}
