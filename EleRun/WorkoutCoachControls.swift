import SwiftUI

/// Live, checkpointed choices for this workout, not the saved workout defaults.
struct WorkoutCoachControls: View {
    @Environment(EleRunStore.self) private var store

    private var coach: Binding<CoachVoice> {
        Binding(get: { store.state.activeSession?.options?.selectedCoach ?? .sarah },
                set: { store.setSessionCoach($0) })
    }

    private var chatty: Binding<Bool> {
        Binding(get: { store.state.activeSession?.options?.chatty ?? true },
                set: { store.setSessionChatty($0) })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            coachPicker
            Divider()
            chattyToggle
        }
        .runCard(padding: 16)
    }

    private var coachPicker: some View {
        Picker("Coach", selection: coach.selectionFeedback()) {
            ForEach(CoachRecordingLibrary.availableVoices) { voice in
                Text(title(for: voice)).tag(voice)
            }
        }
        .pickerStyle(.menu).tint(RunStyle.orange)
        .accessibilityHint("Changes the voice for upcoming cues in this workout.")
        .accessibilityIdentifier("workout.coach")
    }

    private var chattyToggle: some View {
        Toggle(isOn: chatty.selectionFeedback()) {
            VStack(alignment: .leading, spacing: 4) {
                Label("Chatty", systemImage: "quote.bubble").font(.subheadline.weight(.semibold))
                Text(chatty.wrappedValue
                     ? "Phase cues + occasional encouragement"
                     : "Not chatty · Essential cues only")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .toggleStyle(.switch).tint(RunStyle.orange)
        .accessibilityHint("On adds occasional coaching. Off keeps phase transitions and finish only.")
        .accessibilityIdentifier("workout.chatty")
    }

    private func title(for voice: CoachVoice) -> String {
        switch voice {
        case .pedroSpanish, .oliviaSpanish: "\(voice.name) ES"
        default: voice.name
        }
    }
}
