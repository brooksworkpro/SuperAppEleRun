import SwiftUI

struct AppleHealthView: View {
    @Environment(EleRunStore.self) private var journal
    @Environment(\.scenePhase) private var scenePhase
    private var health: HealthManager { journal.health }

    var body: some View {
        List {
            introduction.emberSection()
            if health.isAvailable {
                connection.emberSection()
                if let failure = health.accessFailure { accessFailureSection(failure).emberSection() }
                permissionHelp.emberSection()
                if journal.preferences.healthRequested == true {
                    dateOfBirthSection.emberSection()
                    ForEach(HealthField.allCases) { field in fieldSection(field).emberSection() }
                    Section {
                        Button("Refresh shared data") { Task { await health.refresh(journal: journal, force: true) } }
                        Button("Stop using Health data", role: .destructive, action: disconnect)
                    }.emberSection()
                }
                if let message = health.message { Section { Text(message).font(RunType.subheadline).foregroundStyle(RunStyle.secondaryText) }.emberSection() }
            } else {
                Section { Text("Apple Health isn’t available here. Manual entries still work.") }.emberSection()
            }
            Section("Workouts") {
                Text("Open a saved workout in Plan to export it. Sample workouts can’t be exported.")
                Text("Local edits and deletions don’t change Health. Re-export to update, or manage it in Health.")
            }.font(RunType.subheadline).emberSection()
        }.emberList().buttonStyle(.feedbackAutomatic).navigationTitle("Apple Health").navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
    }
    private var introduction: some View {
        Section {
            VStack(alignment: .leading, spacing: 12) {
                Image(systemName: "heart.fill").font(RunType.largeTitle).foregroundStyle(RunStyle.primaryText)
                Text("Your data. Your choice.").font(.title2.bold())
                Text("Health is optional. Choose shared fields here or keep manual entries.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }.padding(.vertical, 8)
        }
    }
    private var connection: some View {
        Section {
            Button {
                Task { await health.connect(journal: journal) }
            } label: {
                HStack {
                    Text(health.accessFailure == nil ? "Choose Health access" : "Try Health access again")
                    Spacer()
                    if health.busy { ProgressView() }
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(health.busy || scenePhase != .active)
            .accessibilityIdentifier("health.requestAccess")
            Text("Choose what to share in Apple’s prompt. Workout export access is requested separately.")
            Text("Apple keeps read permissions private. Only returned samples appear here.")
        }.font(.subheadline)
    }

    private func accessFailureSection(_ failure: HealthAccessFailure) -> some View {
        Section {
            Label(failure.title, systemImage: "exclamationmark.triangle")
                .font(.headline)
            Text(failure.recovery).font(.subheadline)
            Text("Your profile, workouts and manual entries are unchanged.")
                .font(.caption).foregroundStyle(.secondary)
            DisclosureGroup("Error details") {
                Text(failure.diagnostic)
                    .font(.caption.monospaced())
                    .textSelection(.enabled)
                    .accessibilityIdentifier("health.accessErrorDetails")
            }
        }
    }

    private var permissionHelp: some View {
        Section("Change Health permissions") {
            Text("Health → profile picture → Privacy → Apps → EleRun. Choose what to share.")
            Text("iOS may not show the prompt again. If EleRun isn’t listed, choose Health access here first.")
            Text("Return to EleRun to refresh readings.")
            Link("Apple's Health access instructions", destination: URL(string: "https://support.apple.com/en-us/108779")!)
        }.font(.subheadline)
    }
    private var dateOfBirthSection: some View {
        Section("Date of birth") {
            if let birthDate = journal.state.healthSnapshot?.dateOfBirth,
               birthDate.age() != nil, let date = birthDate.date {
                LabeledContent("Available date", value: date.formatted(date: .abbreviated, time: .omitted))
                if let readAt = journal.state.healthSnapshot?.refreshedAt {
                    Text("Apple Health · read \(readAt.formatted(date: .abbreviated, time: .shortened))")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Toggle("Use Apple Health for age", isOn: Binding(
                    get: { journal.usesHealthDateOfBirth },
                    set: { journal.setHealthDateOfBirthPreference(enabled: $0) }))
                Text("Edit Age in My measurements to use a manual age.")
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                Text("No shared date of birth. Using your manual age.")
                    .font(.subheadline).foregroundStyle(.secondary)
                if journal.usesHealthDateOfBirth {
                    Button("Keep age manual") { journal.setHealthDateOfBirthPreference(enabled: false) }
                }
            }
        }
    }
    private func fieldSection(_ field: HealthField) -> some View {
        Section(field.title) {
            if let reading = journal.state.healthSnapshot?.reading(field) {
                LabeledContent("Available sample", value: reading.formatted(field, units: journal.preferences.units))
                Text("\(reading.source) · \(reading.date.formatted(date: .abbreviated, time: .shortened))")
                    .font(.caption).foregroundStyle(.secondary)
                Toggle("Use Apple Health for this field", isOn: Binding(get: { journal.usesHealth(field) }, set: { journal.setHealthPreference(field, enabled: $0) }))
                if field == .vo2 {
                    Text("The newest reliable result is used, regardless of source.").font(.caption).foregroundStyle(.secondary)
                }
            } else {
                Text(field == .vo2 ? "No recent VO₂max. Using your entered result or available profile estimate." : "No recent reading. Using your manual entry.")
                    .font(.subheadline).foregroundStyle(.secondary)
                if journal.usesHealth(field) {
                    Button("Keep this field manual") { journal.setHealthPreference(field, enabled: false) }
                }
            }
        }
    }
    private func disconnect() {
        var preferences = journal.preferences
        preferences.healthRequested = false
        preferences.healthPreferredFields = []
        UserDefaults.standard.set(false, forKey: "healthAutomaticFields-v2")
        journal.setPreferences(preferences)
        journal.saveHealthSnapshot(nil)
        health.accessFailure = nil
        health.message = "EleRun no longer uses Health data. Revoke access in Health → profile → Apps → EleRun."
    }
}
