import SwiftUI

struct WorkoutSettingsView: View {
    @Environment(EleRunStore.self) private var journal
    var body: some View {
        Form {
            Section("Recording") {
                Picker("Default workout", selection: option(\.mode).selectionFeedback()) {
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
            Picker("Preferred workout", selection: Binding(get: { journal.preferredWorkout }, set: { kind in
                var preferences = journal.preferences
                preferences.preferredWorkout = kind
                journal.setPreferences(preferences)
            }).selectionFeedback()) {
                ForEach(WorkoutKind.allCases) { Text($0.rawValue).tag($0) }
            }
            Text("Your chosen time is an upper limit. The first two weeks start a little shorter, with easy walking or short beginner jogs. Selected days stay yours; adjacent jogging days become recovery walks.")
                .font(.caption).foregroundStyle(.secondary)
            Text("Each new workout reviews your recent activity and check-in. Comfortable, completed weeks can add a little time, then a little jogging. Hard effort, incomplete sessions, missed days or poor recovery hold or ease the plan. Warning symptoms stop the recommendation.")
                .font(.caption).foregroundStyle(.secondary)
            Text("No speed or heart-rate targets, fitness scores or automatic VO₂max changes. Works offline, without an account.")
                .font(.caption).foregroundStyle(.secondary)
            NavigationLink("Guidance behind your plan") { TrainingGuidanceView() }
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
