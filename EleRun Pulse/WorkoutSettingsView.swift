import SwiftUI

struct WorkoutSettingsView: View {
    @Environment(EleRunStore.self) private var journal
    var body: some View {
        Form {
            Section("Recording") {
                Picker("Default workout", selection: option(\.mode)) {
                    ForEach(RecordingMode.allCases) { Text($0.rawValue).tag($0) }
                }
                Text("Outdoor workouts request location only when you start. Indoor workouts keep GPS off and let you enter treadmill distance after finishing.")
                    .font(.caption).foregroundStyle(.secondary)
                Toggle("Automatic pause & resume", isOn: option(\.autoPause))
                Text("Works in every phase using motion and step-stop events, with GPS movement as an outdoor cross-check. Carry your iPhone: leaving it on a treadmill shelf cannot detect your steps. Motion permission is required; lost GPS alone never means you stopped.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            CoachVoiceSection()
            trainingSection
            Section {
                NavigationLink { AppleHealthView() } label: { Label("Apple Health", systemImage: "heart") }
                Text("Outdoor tracking and spoken cues can continue with the phone locked when iOS permits background execution. On iOS 26+, Health workout access supports indoor background coaching. Earlier systems may suspend indoor cues; keep EleRun open if you need every spoken cue.")
                    .font(.caption).foregroundStyle(.secondary)
                Text("A force-quit, restart, lost permission, or system interruption can stop recording. Reopened workouts pause at their last saved checkpoint rather than inventing movement.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }.navigationTitle("Workout & coaching").navigationBarTitleDisplayMode(.inline)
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
            Text("Two comfortable ratings on different days may move the plan up one step, at most once in seven days. Hard or too-much ratings step it back. Sessions shorter than 70% of the plan do not move it up. Time away, a low-recovery check-in, and every fourth week make the plan easier.")
                .font(.caption).foregroundStyle(.secondary)
            Text("These are EleRun’s planning rules, not a medically prescribed exercise program. The app does not set a speed or target heart rate, or assume that a workout improved your fitness.")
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
