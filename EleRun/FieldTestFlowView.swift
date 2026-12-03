import SwiftUI
import UIKit

struct FieldTestFlowView: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var runtime: FieldTestRuntime
    @State private var warmedUp = false
    @State private var measuredCourse = false
    @State private var fitToTest = false
    @State private var pulseUnaffected = false
    @State private var regularRunner = false
    @State private var helperReady = false
    @State private var useGPS = false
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
                .navigationTitle(kind.title(units: store.preferences.units)).navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close", action: close) } }
                .interactiveDismissDisabled(runtime.phase != .ready)
                .sheet(isPresented: $showProfile) { ProfileEditor(startFresh: store.state.isDemo) }
                .alert("Discard this attempt?", isPresented: $confirmDiscard) {
                    Button("Discard", role: .destructive) { runtime.cleanup(); dismiss() }
                    Button("Keep open", role: .cancel) { }
                } message: { Text("An unfinished test does not create a fitness result.") }
                .onChange(of: useGPS) { _, enabled in runtime.prepareGPS(enabled) }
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
        List {
            Section {
                Label(kind.method, systemImage: kind.symbol).font(.title3.bold()).foregroundStyle(RunStyle.orange)
                Text(kind.subtitle).font(.subheadline)
                Text(kind.population).font(.footnote).foregroundStyle(.secondary)
            }
            Section("Before you test") {
                Text("This app cannot clear you for exercise. Do not test if you feel unwell, have symptoms, or have been advised not to exercise. Ask a qualified health professional about conditions or medicines that affect exercise.")
                Text("Stop immediately for chest pain, faintness, severe or unusual breathlessness, or other warning symptoms. Seek urgent help when needed; do not keep going to finish the test.")
                    .foregroundStyle(.secondary)
            }.font(.subheadline)
            instructions
            profileSection
            readiness
            startSection
            Section {
                Link("Read the original study", destination: kind.researchURL)
                Link("Practical test instructions", destination: kind == .cooper ? ResearchSources.cooperGuide : ResearchSources.fieldTestGuide)
                Text("A field test uses your exercise performance, but is not guaranteed to be more accurate for you than a profile estimate. Conditions, pacing, timing and pulse measurement affect the result.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
    }
    private var instructions: some View {
        Section("Test instructions") {
            ForEach(Array(kind.instructions(units: store.preferences.units).enumerated()), id: \.offset) { index, text in
                HStack(alignment: .top, spacing: 12) {
                    Text("\(index + 1)").font(.caption.bold()).foregroundStyle(RunStyle.orange)
                        .frame(width: 22, height: 22).background(RunStyle.orange.opacity(0.12), in: Circle())
                    Text(text).font(.subheadline)
                }.padding(.vertical, 3)
            }
        }
    }
    private var profileSection: some View {
        Section("Profile used for this test") {
            LabeledContent("Age", value: "\(store.profile.age)")
            LabeledContent("Study group", value: store.profile.referenceSex.rawValue)
            if kind.needsPulse { LabeledContent("Weight", value: store.preferences.units.weight(store.profile.weightKG)) }
            Button(store.state.isDemo ? "Set up my own profile" : "Correct my profile") { showProfile = true }
            if let issue = kind.eligibilityIssue(age: store.profile.age, sex: store.profile.referenceSex) {
                Text(issue).font(.footnote).foregroundStyle(.secondary)
            }
        }
    }
    private var readiness: some View {
        Section("Confirm before starting") {
            Toggle("I have warmed up for at least 5 minutes", isOn: $warmedUp)
            Toggle("I have a flat, measured outdoor course and safe conditions", isOn: $measuredCourse)
            Toggle("I feel well, have no exercise restriction, and have sought advice for relevant health concerns", isOn: $fitToTest)
            if kind.needsPulse {
                Toggle("I can measure my finish pulse; no medicine or condition makes it unsuitable for this test", isOn: $pulseUnaffected)
            }
            if kind != .rockport {
                Toggle("I already run or jog regularly and comfortably", isOn: $regularRunner)
            }
            if kind == .cooper {
                Toggle("A helper can watch the timer and mark my position at 12:00", isOn: $helperReady)
            }
            Toggle("Show optional GPS distance", isOn: $useGPS)
            if useGPS {
                Text(runtime.gps.hasFix ? runtime.gps.status(units: store.preferences.units) : "GPS is optional. If it is unavailable, time your measured course without it.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Text("GPS is only a distance reference, not proof of a measured course. Keep this screen open and the phone unlocked. Leaving the app cancels the attempt. Timing never pauses automatically.")
                .font(.footnote).foregroundStyle(.secondary)
        }.tint(RunStyle.orange)
    }
    private var startSection: some View {
        Section {
            if let blocker = startBlocker {
                Text(blocker).font(.subheadline).foregroundStyle(.secondary)
                Button("Back to Fitness check") { dismiss() }
            } else {
                Button("Start test", action: start).font(.headline).foregroundStyle(RunStyle.orange)
                    .accessibilityIdentifier("fitnessTest.start")
            }
            if let validation { Text(validation).font(.footnote).foregroundStyle(.red) }
        }
    }
    private var startBlocker: String? {
        if store.state.isDemo { return "Set up your own profile before taking a test. Sample measurements must not be used to calculate your result." }
        if store.safetyHold { return "Your check-in includes warning symptoms. Do not start a fitness test. Seek medical advice; for severe symptoms now, contact local emergency services." }
        if store.state.activeSession != nil { return "Finish or discard your current workout before starting a fitness test." }
        return kind.eligibilityIssue(age: store.profile.age, sex: store.profile.referenceSex)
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
                if useGPS {
                    VStack(spacing: 6) {
                        Text("GPS reference: \(store.preferences.units.distance(runtime.gpsMeters / 1000))").font(.headline)
                        Text(runtime.gps.status(units: store.preferences.units)).font(.caption).foregroundStyle(.secondary)
                        Text("Do not finish from GPS alone.").font(.caption).foregroundStyle(.secondary)
                    }.runCard()
                }
                Text("Stop for warning symptoms. Do not continue just to obtain a result.").font(.footnote).foregroundStyle(.secondary)
                Button("Stop test — no result", role: .destructive) {
                    runtime.abort("You stopped the test. No fitness estimate was created. Take care of yourself before considering another attempt.")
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
        guard startBlocker == nil else { validation = startBlocker; return }
        guard warmedUp, measuredCourse, fitToTest,
              !kind.needsPulse || pulseUnaffected,
              kind == .rockport || regularRunner,
              kind != .cooper || helperReady else {
            validation = "Read and confirm each preparation item first. If any item does not apply, do not start this test."
            return
        }
        guard store.profile.weightKG.isFinite, (25...300).contains(store.profile.weightKG) else {
            validation = "Check your saved profile weight before starting."; return
        }
        testProfile = store.profile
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
            runtime.abort("The app left the screen or the phone locked. This test was interrupted, so no VO₂max estimate was created.")
            runtime.gps.stop()
        } else if phase == .active, runtime.phase == .ready, useGPS {
            runtime.prepareGPS(true)
        }
    }
    private func close() {
        if runtime.phase == .running || runtime.phase == .finished { confirmDiscard = true }
        else { dismiss() }
    }
}
