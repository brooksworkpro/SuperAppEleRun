import AVFoundation
import SwiftUI

struct WorkoutSettingsView: View {
    @Environment(EleRunStore.self) private var journal
    @State private var speaker = VoiceCoach()
    private var voices: [AVSpeechSynthesisVoice] {
        AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix("en") }.sorted { $0.name < $1.name }
    }
    var body: some View {
        Form {
            Section("Recording") {
                Picker("Default workout", selection: option(\.mode)) {
                    ForEach(RecordingMode.allCases) { Text($0.rawValue).tag($0) }
                }
                Text("Outdoor workouts request location only when you start. Indoor workouts keep GPS off and let you enter treadmill distance after finishing.")
                    .font(.caption).foregroundStyle(.secondary)
                if journal.workoutOptions.mode == .outdoor {
                    Toggle("Motion-assisted auto-pause", isOn: option(\.autoPause))
                    Text("Pauses only when reliable GPS speed and stationary motion agree. Weak or missing GPS is never treated as stillness. Slow walking counts; pause manually if motion access is unavailable.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            voiceSection
            trainingSection
            Section {
                NavigationLink { AppleHealthView() } label: { Label("Apple Health", systemImage: "heart") }
                Text("Outdoor tracking and spoken cues can continue with the phone locked when iOS permits background execution. On iOS 26+, Health workout access supports indoor background coaching. Earlier systems may suspend indoor cues; keep EleRun open if you need every spoken cue.")
                    .font(.caption).foregroundStyle(.secondary)
                Text("A force-quit, restart, lost permission, or system interruption can stop recording. Reopened workouts pause at their last saved checkpoint rather than inventing movement.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }.navigationTitle("Workout & coaching").navigationBarTitleDisplayMode(.inline)
            .onDisappear { speaker.stop() }
    }
    private var voiceSection: some View {
        Section("Voice coach") {
            Toggle("Spoken phase cues", isOn: option(\.voice))
            if journal.workoutOptions.voice {
                Toggle("Occasional encouragement", isOn: option(\.encouragement))
                Picker("Voice", selection: Binding(get: { journal.workoutOptions.voiceIdentifier ?? "system" }, set: { id in
                    var options = journal.workoutOptions
                    options.voiceIdentifier = id == "system" ? nil : id
                    save(options)
                })) {
                    Text("System English voice").tag("system")
                    ForEach(voices, id: \.identifier) { Text("\($0.name) · \($0.language)").tag($0.identifier) }
                }
                LabeledContent("Voice level") { Slider(value: option(\.voiceVolume), in: 0.2...1).frame(maxWidth: 160) }
                Button("Preview voice") {
                    speaker.begin(journal.workoutOptions)
                    speaker.speak("I'll guide the phase changes and remind you to keep it comfortable. Your pace is yours to choose.", priority: true)
                }
                Text("Music is gently ducked during speech, then restored. Voice cannot exceed your iPhone's output volume; adjust it with the side buttons. Cues use installed iPhone voices and do not need a microphone.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }
    private var trainingSection: some View {
        Section("Adaptive plan") {
            Picker("Starting point", selection: Binding(get: { journal.preferences.startingStage ?? 1 }, set: { stage in
                var preferences = journal.preferences
                preferences.startingStage = stage
                journal.setPreferences(preferences)
            })) {
                ForEach(0..<TrainingEngine.ladder.count, id: \.self) { index in
                    Text("\(index + 1). \(TrainingEngine.ladder[index].title)").tag(index)
                }
            }
            Text("Choose only a starting point already comfortable for you. Your selected session time is an upper limit, not a demand.").font(.caption).foregroundStyle(.secondary)
            Text("Two comfortable ratings on different days may advance one rung, at most once in seven days. Hard or too-much ratings step back. Short sessions never advance the plan. Time away, a low-recovery check-in, and every fourth week ease it back.")
                .font(.caption).foregroundStyle(.secondary)
            Text("These are coaching heuristics adapted from the original EleRun ladder, not a clinically validated prescription. No speed, heart-rate target, or simulated fitness gain is required.")
                .font(.caption).foregroundStyle(.secondary)
        }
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
