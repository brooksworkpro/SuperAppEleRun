import SwiftUI

/// The existing session-only switches, shared by the live Options sheet.
struct WorkoutQuickControls: View {
    @Environment(EleRunStore.self) private var store
    enum Choice { case voice, autoPause }
    let choice: Choice

    private var voice: Binding<Bool> {
        Binding(get: { store.state.activeSession?.options?.voice ?? false },
                set: { store.setSessionVoice($0) })
    }
    private var autoPause: Binding<Bool> {
        Binding(get: { store.state.activeSession?.options?.autoPause ?? false },
                set: { store.setSessionAutoPause($0) })
    }

    var body: some View {
        switch choice {
        case .voice: control("Voice", value: voice, identifier: "workout.voice")
        case .autoPause: control("Auto-pause", value: autoPause, identifier: "workout.autoPause")
        }
    }

    private func control(_ title: String, value: Binding<Bool>, identifier: String) -> some View {
        Toggle(title, isOn: value.selectionFeedback())
            .font(RunType.subheadline).toggleStyle(.switch).tint(RunStyle.orange)
            .frame(minHeight: 44)
            .accessibilityLabel(title == "Auto-pause" ? "Automatic pause and resume" : "Voice coaching")
            .accessibilityAction { value.wrappedValue.toggle() }
            .accessibilityIdentifier(identifier)
    }
}

struct WorkoutOptionsSheet: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let session: ActiveSession
    let requestDiscard: () -> Void
    private var outdoor: Bool { session.options?.mode == .outdoor }
    private var runtime: WorkoutRuntime { store.runtime }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.x24) {
                    route
                    coaching
                    recording
                    discardAction
                }.padding(20)
            }
            .scrollBounceBehavior(.basedOnSize)
            .navigationTitle("Options").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { AppBackButton() } }
        }
        .emberScreen().presentationDetents([.medium, .large])
    }

    @ViewBuilder private var route: some View {
        if outdoor, let capture = runtime.capture, capture.points.count > 1 {
            WorkoutRouteView(capture: capture).frame(height: 180)
        }
    }

    private var coaching: some View {
        VStack(alignment: .leading, spacing: Space.x12) {
            Eyebrow(text: "Coaching")
            VStack(alignment: .leading, spacing: Space.x12) {
                WorkoutQuickControls(choice: .voice)
                Divider()
                WorkoutCoachControls()
            }.runCard(padding: 16)
        }
    }

    private var recording: some View {
        VStack(alignment: .leading, spacing: Space.x12) {
            Eyebrow(text: "Recording")
            VStack(alignment: .leading, spacing: Space.x12) {
                if outdoor {
                    WorkoutQuickControls(choice: .autoPause)
                    Divider()
                }
                Label(outdoor ? "Outdoor" : "Indoor", systemImage: outdoor ? "location" : "figure.walk")
                    .font(RunType.headline)
                if outdoor { outdoorStatus }
            }.runCard(padding: 16)
        }
    }

    private var outdoorStatus: some View {
        VStack(alignment: .leading, spacing: Space.x12) {
            Text(session.isPaused ? "GPS distance paused" : runtime.gps.status(units: store.preferences.units))
            if session.options?.autoPause == true { Text(runtime.motion.status) }
            if let capture = runtime.capture, let ascent = WorkoutElevation(capture: capture).ascent {
                LabeledContent("Elevation gain", value: store.preferences.units.elevation(ascent))
            }
            Text("GPS distance and ascent are estimates.")
        }.font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
    }

    private var discardAction: some View {
        VStack(spacing: Space.x12) {
            Button("Discard workout", role: .destructive) {
                requestDiscard()
                dismiss()
            }.font(RunType.subheadline).frame(minHeight: 44)
            Text("Closing keeps the workout running or paused.")
                .font(RunType.caption).foregroundStyle(RunStyle.secondaryText).multilineTextAlignment(.center)
        }.frame(maxWidth: .infinity)
    }
}
