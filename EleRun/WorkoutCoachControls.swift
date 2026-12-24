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
            if chatty.wrappedValue, store.state.activeSession?.options?.voice == true {
                CoachFocusPicker(focus: Binding(get: { store.state.activeSession?.options?.focus ?? .adaptive },
                                                set: { store.setSessionFocus($0) }))
            }
        }
    }

    private var coachPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Coach").font(.subheadline.weight(.semibold))
                Spacer()
                Text(coach.wrappedValue.workoutTitle).font(.caption).foregroundStyle(.secondary)
            }
            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(CoachRecordingLibrary.availableVoices) { voice in
                            coachButton(voice).id(voice)
                        }
                    }.padding(.vertical, 2)
                }
                .scrollIndicators(.hidden)
                .onAppear { proxy.scrollTo(coach.wrappedValue, anchor: .center) }
                .onChange(of: coach.wrappedValue) { _, voice in proxy.scrollTo(voice, anchor: .center) }
            }
        }
    }

    private func coachButton(_ voice: CoachVoice) -> some View {
        let selected = coach.wrappedValue == voice
        return Button { coach.wrappedValue = voice } label: {
            Chip(title: voice.workoutTitle, selected: selected)
                .frame(minHeight: 44).contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(voice.workoutTitle) coach")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityHint("Uses this voice for upcoming cues in this workout.")
        .accessibilityIdentifier("workout.coach.\(voice.rawValue)")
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

}

extension CoachVoice {
    var workoutTitle: String {
        switch self {
        case .pedroSpanish, .oliviaSpanish: "\(name) ES"
        default: name
        }
    }
}

struct CoachFocusPicker: View {
    @Binding var focus: CoachFocus
    var body: some View {
        VStack(alignment: .leading, spacing: Space.x4) {
            // A menu picker drops its label outside a form.
            LabeledContent("Coaching focus") {
                Picker("Coaching focus", selection: $focus) {
                    ForEach(CoachFocus.allCases, id: \.self) { Text($0.title).tag($0) }
                }.pickerStyle(.menu).labelsHidden().accessibilityIdentifier("coach.focus")
            }
            Text(focus.detail).font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
        }
    }
}
