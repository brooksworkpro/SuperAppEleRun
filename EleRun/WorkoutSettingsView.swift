import SwiftUI

struct WorkoutSettingsView: View {
    @Environment(EleRunStore.self) private var journal
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var pendingLevel: JogLevel?
    var body: some View {
        Form {
            Section("Recording") {
                // A menu shortens "Outdoor GPS" in the largest text sizes; a list of both choices wraps.
                if typeSize.isAccessibilitySize { modePicker.pickerStyle(.inline) } else { modePicker }
                Text("Outdoor uses GPS. Indoor uses a timer; enter distance afterward.")
                    .font(.caption).foregroundStyle(.secondary)
                if journal.workoutOptions.mode == .outdoor {
                    Toggle("Automatic pause & resume", isOn: option(\.autoPause))
                    Text("Auto-pause needs motion access. Carry your phone.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }.emberSection()
            CoachVoiceSection()
            // Live heart rate: iOS 26+ sensors, or an Apple Watch with EleRun on any supported iOS.
            if #available(iOS 26, *) { heartRateSection.emberSection() }
            else if WatchWorkoutLink.shared.watchAppInstalled { heartRateSection.emberSection() }
            trainingSection.emberSection()
            jogLevelSection.emberSection()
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
    private var modePicker: some View {
        Picker("Default workout", selection: option(\.mode).selectionFeedback()) {
            ForEach(RecordingMode.allCases) { Text($0.rawValue).tag($0) }
        }
    }
    private var heartRateSection: some View {
        Section("Heart rate") {
            Toggle("My medication affects my heart rate", isOn: Binding(
                get: { journal.preferences.medicationAffectsHeartRate == true },
                set: { on in
                    var preferences = journal.preferences
                    preferences.medicationAffectsHeartRate = on ? true : nil
                    journal.setPreferences(preferences)
                }))
            Text("Hides the heart rate target during interval efforts. The breathing cue stays.")
                .font(.caption).foregroundStyle(.secondary)
        }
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
            Text("Sessions use your whole chosen time: Couch to 5K walks between jogs, then any time left as a walk before the cool-down. Choose Easy walk or Walk & jog each time.")
                .font(.caption).foregroundStyle(.secondary)
            Text("Every two finished sessions add up to 10% more jogging. Check-ins and recent workouts can hold or ease it.")
                .font(.caption).foregroundStyle(.secondary)
            Text("Works offline. No account needed.")
                .font(.caption).foregroundStyle(.secondary)
            NavigationLink { TrainingGuidanceView() } label: {
                SettingsRow(title: "Guidance behind your plan", icon: "book", chevron: false)
            }
        }
    }
    private var jogLevelSection: some View {
        let current = journal.preferences.startingJog?.level
        return Section {
            Picker(selection: Binding<JogLevel?>(get: { current }, set: { level in
                // Changing the level starts Walk & jog again, so it asks first.
                if let level, level != current { pendingLevel = level }
            })) {
                ForEach(JogLevel.allCases) { Text($0.title).tag(Optional($0)) }
            } label: { EmptyView() }
            .pickerStyle(.inline).labelsHidden()
            Text(current.map { "Walk & jog started with \($0.patternSummary). Changing this starts Walk & jog again at that level." }
                 ?? "Not set: Walk & jog builds on your recent sessions. Choosing an answer starts Walk & jog again at that level.")
                .font(.caption).foregroundStyle(.secondary)
        } header: {
            Text("Right now, how long can you jog without stopping?").textCase(nil)
        }
        .alert("Start Walk & jog again?", isPresented: Binding(get: { pendingLevel != nil }, set: { if !$0 { pendingLevel = nil } }),
               presenting: pendingLevel) { level in
            Button("Start again") { journal.setStartingJog(level); pendingLevel = nil }
            Button("Cancel", role: .cancel) { pendingLevel = nil }
        } message: { level in
            Text("Your next Walk & jog starts with \(level.patternSummary), fitted to your session time. Your history stays.")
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
