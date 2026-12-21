import SwiftUI

/// Shared by You and Workout & coaching so the same saved choice drives both.
struct CoachVoiceSection: View {
    @Environment(EleRunStore.self) private var journal
    @Environment(\.colorScheme) private var scheme
    @Environment(\.emberNight) private var ember
    @State private var speaker = VoiceCoach()
    @State private var previewFailed = false

    var body: some View {
        Section {
            ForEach(CoachRecordingLibrary.availableVoices) { voice in voiceRow(voice) }
            chattyControl
            if journal.workoutOptions.chatty && journal.workoutOptions.voice {
                CoachFocusPicker(focus: option(\.focus))
            }
            Toggle(isOn: option(\.voice)) {
                SettingsRow(title: "Spoken phase cues", icon: "speaker.wave.2")
            }
            LabeledContent("Voice level") {
                Slider(value: option(\.voiceVolume), in: 0.2...1)
                    .frame(maxWidth: 160).accessibilityLabel("Voice level")
            }
        } header: {
            Text("Voice coach")
        } footer: {
            VStack(alignment: .leading, spacing: 8) {
                if !CoachRecordingLibrary.availableVoices.contains(journal.workoutOptions.selectedCoach) {
                    Text("Your saved coach isn’t available yet. Choose another voice.")
                }
                Text("All voices work offline. Changes apply to new workouts.")
                Text("Music lowers during cues, then returns. Use your phone’s volume controls.")
            }
        }
        .listRowBackground(RunStyle.card(scheme))
        .listRowSeparatorTint(ember ? RunStyle.border : nil)
        .onAppear {
            speaker.onFailure = { error in
                NSLog("EleRun coach preview failed: %@", error as NSError)
                previewFailed = true
            }
        }
        .onDisappear { speaker.stop() }
        .onChange(of: journal.workoutOptions) { _, _ in speaker.stop() }
        .alert("Voice preview couldn't play", isPresented: $previewFailed) {
            Button("OK", role: .cancel) { }
        } message: {
            Text("Check your iPhone volume and audio output in Control Center, then try again.")
        }
    }

    private var chattyControl: some View {
        Toggle(isOn: option(\.chatty)) {
            VStack(alignment: .leading, spacing: 4) {
                SettingsRow(title: "Chatty", icon: "quote.bubble")
                Text(journal.workoutOptions.chatty
                     ? "Phase cues + occasional encouragement"
                     : "Not chatty · Essential cues only")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .accessibilityHint("On adds occasional coaching. Off keeps phase transitions and finish only.")
        .accessibilityIdentifier("coach.chatty")
    }

    private func voiceRow(_ voice: CoachVoice) -> some View {
        HStack(spacing: 14) {
            Button { select(voice) } label: {
                HStack(spacing: 12) {
                    Image(systemName: journal.workoutOptions.selectedCoach == voice ? "checkmark.circle.fill" : "circle")
                        .font(.body.weight(.medium))
                        .foregroundStyle(ember ? RunStyle.primaryText : journal.workoutOptions.selectedCoach == voice ? RunStyle.orange : Color.secondary)
                        .frame(width: ember ? 30 : 32, height: ember ? 30 : 36)
                        .background(ember ? RunStyle.elevated : .clear, in: RoundedRectangle(cornerRadius: Radius.icon, style: .continuous))
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(voice.name) · \(voice.language)").font(.body.weight(.medium))
                        Text(voice.gender).font(.subheadline).foregroundStyle(.secondary)
                        Text(voice.blurb).font(.caption).foregroundStyle(.secondary)
                    }.foregroundStyle(.primary)
                    Spacer(minLength: 0)
                }.contentShape(Rectangle())
            }
            .buttonStyle(.feedbackPlain)
            .accessibilityLabel("Select \(voice.name), \(voice.gender.lowercased()) coach, \(voice.language)")
            .accessibilityValue(journal.workoutOptions.selectedCoach == voice ? "Selected" : "Not selected")
            .accessibilityIdentifier("coach.select.\(voice.rawValue)")
            previewButton(voice)
                .accessibilityIdentifier("coach.preview.\(voice.rawValue)")
        }.padding(.vertical, 8)
    }

    @ViewBuilder private func previewButton(_ voice: CoachVoice) -> some View {
        if ember {
            GlassCircleButton(symbol: "play.fill", accessibilityLabel: "Preview \(voice.name), \(voice.language)") { preview(voice) }
        } else {
            Button { preview(voice) } label: {
                Image(systemName: "play.circle.fill").font(.title2).frame(minWidth: 44, minHeight: 44)
            }.buttonStyle(.feedbackBorderless).tint(RunStyle.orange)
                .accessibilityLabel("Preview \(voice.name), \(voice.language)")
        }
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
