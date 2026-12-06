import SwiftUI

struct WorkoutSettingsView: View {
    @Environment(EleRunStore.self) private var journal
    var body: some View {
        Form {
            Section("Recording") {
                Picker("Default workout", selection: option(\.mode).selectionFeedback()) {
                    ForEach(RecordingMode.allCases) { Text($0.rawValue).tag($0) }
                }
                Text("Outdoor uses GPS. Indoor uses a timer; enter distance afterward.")
                    .font(.caption).foregroundStyle(.secondary)
                if journal.workoutOptions.mode == .outdoor {
                    Toggle("Automatic pause & resume", isOn: option(\.autoPause))
                    Text("Auto-pause needs motion access. Carry your phone.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }.emberSection()
            CoachVoiceSection()
            trainingSection.emberSection()
            Section {
                NavigationLink { AppleHealthView() } label: { Label("Apple Health", systemImage: "heart") }
                Text("Outdoor cues can continue while locked. Indoor cues need iOS 26+ workout access; otherwise keep EleRun open. iOS may interrupt recording.")
                    .font(.caption).foregroundStyle(.secondary)
                Text("Interrupted workouts reopen paused at their last saved checkpoint.")
                    .font(.caption).foregroundStyle(.secondary)
            }.emberSection()
        }.emberList().navigationTitle("Workout & coaching").navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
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
            Text("Your chosen time is a limit. The first two weeks start shorter. Choose Easy walk or Walk & jog each time.")
                .font(.caption).foregroundStyle(.secondary)
            Text("Recent workouts and check-ins guide small plan changes.")
                .font(.caption).foregroundStyle(.secondary)
            Text("Works offline. No account needed.")
                .font(.caption).foregroundStyle(.secondary)
            NavigationLink { TrainingGuidanceView() } label: {
                SettingsRow(title: "Guidance behind your plan", icon: "book", chevron: false)
            }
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
