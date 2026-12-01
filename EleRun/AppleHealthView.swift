import SwiftUI

struct AppleHealthView: View {
    @Environment(EleRunStore.self) private var journal
    @Environment(\.scenePhase) private var scenePhase
    private var health: HealthManager { journal.health }

    var body: some View {
        List {
            introduction
            if health.isAvailable {
                connection
                if let failure = health.accessFailure { accessFailureSection(failure) }
                permissionHelp
                if journal.preferences.healthRequested == true {
                    ForEach(HealthField.allCases) { field in fieldSection(field) }
                    Section {
                        Button("Refresh shared data") { Task { await health.refresh(journal: journal) } }
                        Button("Stop using Health data", role: .destructive, action: disconnect)
                    }
                }
                if let message = health.message { Section { Text(message).font(.callout).foregroundStyle(.secondary) } }
            } else {
                Section { Text("Apple Health is not available on this device. Your manual journal works without it.") }
            }
            Section("Workouts") {
                Text("After saving a real workout, open it in Plan and choose Save to Apple Health. EleRun requests workout, distance and route write access only when needed. Sample workouts cannot be exported.")
                Text("Local edits and deletions do not automatically change Apple Health. Export again to update an EleRun workout, or manage it in Health.")
            }.font(.subheadline)
        }.navigationTitle("Apple Health").navigationBarTitleDisplayMode(.inline)
            .task { await health.prepare(journal: journal) }
            .onChange(of: scenePhase) { _, phase in
                guard phase == .active, !health.busy else { return }
                Task { await health.refresh(journal: journal) }
            }
    }
    private var introduction: some View {
        Section {
            VStack(alignment: .leading, spacing: 12) {
                Image(systemName: "heart.fill").font(.largeTitle).foregroundStyle(.pink)
                Text("Your data. Your choice.").font(.title2.bold())
                Text("Health access is optional. Allow the data you want to share in Apple’s popup; EleRun loads recent readings and uses them automatically. You can keep individual fields manual below, and editing a measurement returns that field to manual priority.")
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
            .disabled(health.busy || scenePhase != .active)
            .accessibilityIdentifier("health.requestAccess")
            Text("Grant access in the system popup. Available readings are loaded and selected automatically; no need to type them again. Workout saving is requested separately, only when needed.")
            Text("Apple keeps read choices private. Only samples actually returned appear below; completing the request does not confirm that data was shared.")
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
            Text("Open the Health app, tap your profile picture, then under Privacy choose Apps → EleRun. Turn on only the data you want to share.")
            Text("iOS may not show the permission sheet again after you have made your choices. If EleRun is not listed, return here and choose Health access first.")
            Text("After changing permissions, return to EleRun to refresh available data.")
            Link("Apple's Health access instructions", destination: URL(string: "https://support.apple.com/en-us/108779")!)
        }.font(.subheadline)
    }
    private func fieldSection(_ field: HealthField) -> some View {
        Section(field.title) {
            if let reading = journal.state.healthSnapshot?.reading(field) {
                LabeledContent("Available sample", value: reading.formatted(field, units: journal.preferences.units))
                Text("\(reading.source) · \(reading.date.formatted(date: .abbreviated, time: .shortened))")
                    .font(.caption).foregroundStyle(.secondary)
                Toggle("Use Apple Health for this field", isOn: Binding(get: { journal.usesHealth(field) }, set: { journal.setHealthPreference(field, enabled: $0) }))
                if field == .vo2 && !journal.state.fitnessResults.isEmpty {
                    Text("Your entered fitness results take priority, even with this option on.").font(.caption).foregroundStyle(.secondary)
                }
            } else {
                Text(field == .vo2 ? "No recent VO₂max reading is available. EleRun uses an entered result, or your profile estimate when its details are complete." : "No recent shared reading is available. Your entered measurement is used instead.")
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
        health.message = "Health data is no longer used in EleRun. To revoke permissions, open Health → your profile picture → Apps → EleRun."
    }
}
