import SwiftUI

struct ProfileEditor: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let startFresh: Bool
    @State private var draft = RunnerProfile.fresh
    @State private var loaded = false
    @State private var validation: String?

    var body: some View {
        NavigationStack {
            Form {
                introduction
                personalSection
                measurementsSection
                restingSection
                Section {
                    Text("Entered by you, used by EleRun. Manual measurements are authoritative. Apple Health is not connected in this version.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                if let validation { Section { Text(validation).foregroundStyle(.red) } }
            }
            .navigationTitle(startFresh ? "Make it yours" : "Your measurements")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).bold() }
            }
            .onAppear {
                if !loaded { draft = startFresh ? .fresh : store.profile; loaded = true }
            }
        }
    }

    private var introduction: some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: "person.crop.circle.badge.checkmark").font(.largeTitle).foregroundStyle(RunStyle.orange)
                Text(startFresh ? "Your journey. Your numbers." : "Your body, up to date.").font(.title3.bold())
                Text(startFresh
                    ? "Replace the starting values below with your measurements. Saving starts your own journal and removes the clearly marked sample workouts and fitness results."
                    : "Review and update your measurements anytime. Your changes won't invent fitness progress or alter your workout history.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }.padding(.vertical, 8)
        }
    }

    private var personalSection: some View {
        Section("About you") {
            TextField("First name", text: $draft.name).textContentType(.givenName)
            Stepper("Age: \(draft.age) years", value: $draft.age, in: 18...90)
            Picker("Study reference", selection: $draft.referenceSex) {
                ForEach(ReferenceSex.allCases) { sex in Text(sex.rawValue).tag(sex) }
            }
            Text("HUNT published female and male reference groups. This selection is for the fitness comparison, not gender identity.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private var measurementsSection: some View {
        Section("Measurements · entered by you") {
            numericRow("Height", value: $draft.heightCM, unit: "cm")
            numericRow("Weight", value: $draft.weightKG, unit: "kg")
            Stepper(value: $draft.waistInches, in: 18...80, step: 0.5) {
                HStack {
                    Text("Waist")
                    Spacer()
                    Text("\(draft.waistInches, specifier: "%.1f") in").monospacedDigit().foregroundStyle(.secondary)
                }
            }.accessibilityHint("Changes by half an inch")
            Text("Waist changes in steady 0.5-inch steps. Height, weight, and waist are stored for your records, not used to manufacture a cardio-age score.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private var restingSection: some View {
        Section("Your baseline") {
            Stepper("Resting heart rate: \(draft.restingHR) bpm", value: $draft.restingHR, in: 35...130)
            numericRow("Home elevation", value: $draft.homeElevationM, unit: "m")
            Text("Elevation is stored, but no altitude correction is applied to fitness age. A validated individual correction needs more evidence.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func numericRow(_ title: String, value: Binding<Double>, unit: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField(title, value: value, format: .number.precision(.fractionLength(0...1)))
                .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(maxWidth: 100)
            Text(unit).foregroundStyle(.secondary)
        }
    }

    private func save() {
        guard !draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            validation = "Please enter your first name."; return
        }
        guard draft.heightCM.isFinite, (100...230).contains(draft.heightCM),
              draft.weightKG.isFinite, (30...350).contains(draft.weightKG),
              draft.homeElevationM.isFinite, (-450...6000).contains(draft.homeElevationM) else {
            validation = "Please check height (100–230 cm), weight (30–350 kg), and elevation (−450–6,000 m)."; return
        }
        draft.name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if store.saveProfile(draft, startFresh: startFresh) { dismiss() }
    }
}
