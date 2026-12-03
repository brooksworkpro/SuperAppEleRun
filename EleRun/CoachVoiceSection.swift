import SwiftUI

/// Shared by You and Workout & coaching so the same saved choice drives both.
struct CoachVoiceSection: View {
    @Environment(EleRunStore.self) private var journal
    @State private var speaker = VoiceCoach()
    @State private var previewFailed = false

    var body: some View {
        Section {
            ForEach(CoachVoice.allCases) { voice in voiceRow(voice) }
            Toggle("Spoken phase cues", isOn: option(\.voice))
            Toggle("Occasional encouragement", isOn: option(\.encouragement))
            LabeledContent("Voice level") {
                Slider(value: option(\.voiceVolume), in: 0.2...1, onEditingChanged: { editing in
                    if !editing { AppHaptics.changedSelection() }
                })
                    .frame(maxWidth: 160).accessibilityLabel("Voice level")
            }
        } header: {
            Text("Voice coach")
        } footer: {
            VStack(alignment: .leading, spacing: 8) {
                Text("Both original recorded coaches are free and available offline. Each coach remembers every line you hear, preferring unheard lines and avoiding repeats for seven days when the context allows. Tap a play button to listen; your choice is used for the next workout.")
                Text("A short tone plays right before the coach speaks. Music is lowered during coaching, then restored. Your iPhone volume controls final loudness.")
            }
        }
        .onAppear { speaker.onFailure = { previewFailed = true } }
        .onDisappear { speaker.stop() }
        .onChange(of: journal.workoutOptions) { _, _ in speaker.stop() }
        .alert("Voice preview couldn't play", isPresented: $previewFailed) {
            Button("OK", role: .cancel) { }
        } message: {
            Text("Check your iPhone volume and audio output in Control Center, then try again.")
        }
    }

    private func voiceRow(_ voice: CoachVoice) -> some View {
        HStack(spacing: 14) {
            Button { select(voice) } label: {
                HStack(spacing: 12) {
                    Image(systemName: journal.workoutOptions.selectedCoach == voice ? "checkmark.circle.fill" : "circle")
                        .font(.title3).foregroundStyle(RunStyle.orange)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(voice.name) · \(voice.gender)").font(.body.weight(.semibold))
                        Text(voice.blurb).font(.caption).foregroundStyle(.secondary)
                    }.foregroundStyle(.primary)
                    Spacer(minLength: 0)
                }.contentShape(Rectangle())
            }
            .buttonStyle(.feedbackPlain)
            .accessibilityLabel("Select \(voice.name), \(voice.gender.lowercased()) coach")
            .accessibilityValue(journal.workoutOptions.selectedCoach == voice ? "Selected" : "Not selected")
            .accessibilityIdentifier("coach.select.\(voice.rawValue)")
            Button { preview(voice) } label: {
                Image(systemName: "play.circle.fill").font(.title2)
                    .frame(minWidth: 44, minHeight: 44)
            }
            .buttonStyle(.feedbackBorderless).tint(RunStyle.orange)
            .accessibilityLabel("Preview \(voice.name)")
            .accessibilityIdentifier("coach.preview.\(voice.rawValue)")
        }.padding(.vertical, 4)
    }

    private func select(_ voice: CoachVoice) {
        speaker.stop()
        var options = journal.workoutOptions
        options.coachVoice = voice
        save(options)
    }

    private func preview(_ voice: CoachVoice) {
        var options = journal.workoutOptions
        options.coachVoice = voice
        // Previewing does not change the saved coach or turn coaching on.
        options.voice = true
        speaker.begin(options)
        speaker.preview()
    }

    private func option<Value>(_ keyPath: WritableKeyPath<WorkoutOptions, Value>) -> Binding<Value> {
        Binding(get: { journal.workoutOptions[keyPath: keyPath] }, set: { value in
            var options = journal.workoutOptions
            options[keyPath: keyPath] = value
            save(options)
        })
    }

    private func save(_ options: WorkoutOptions) {
        var preferences = journal.preferences
        preferences.workoutOptions = options
        journal.setPreferences(preferences)
    }
}
