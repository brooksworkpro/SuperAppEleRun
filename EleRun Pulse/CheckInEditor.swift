import SwiftUI

struct CheckInEditor: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var energy = 3
    @State private var recovery = "Okay"
    @State private var restingHR = 65
    @State private var warnings = false
    @State private var note = ""
    @State private var loaded = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("A little check-in.\nA more personal next step.").font(.title2.bold())
                        Text("Listen to your body before chasing a number.").font(.subheadline).foregroundStyle(.secondary)
                    }.padding(.vertical, 8)
                }
                energySection
                Section("Recovery") {
                    Picker("How recovered do you feel?", selection: $recovery) {
                        Text("Fresh").tag("Fresh")
                        Text("Okay").tag("Okay")
                        Text("Tired").tag("Tired")
                    }.pickerStyle(.segmented)
                    Stepper("Resting heart rate: \(restingHR) bpm", value: $restingHR, in: 35...150)
                    Text("A higher resting rate may reflect many things. A rise of 7 bpm triggers an easy-day suggestion only; this is a cautious coaching rule of thumb, not a diagnosis.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                safetySection
                Section("Anything else?") {
                    TextField("How has your week felt?", text: $note, axis: .vertical).lineLimit(3...6)
                }
                Section {
                    PrimaryButton(title: store.currentCheckIn == nil ? "Save check-in" : "Update check-in", symbol: "checkmark", action: save)
                        .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
                }
            }
            .navigationTitle("Weekly check-in").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .onAppear(perform: load)
        }
    }

    private var energySection: some View {
        Section("Your energy today") {
            HStack(spacing: 8) {
                ForEach(1...5, id: \.self) { value in
                    Button { energy = value } label: {
                        VStack(spacing: 8) {
                            Image(systemName: value <= 2 ? "battery.25percent" : value == 3 ? "battery.50percent" : "battery.100percent")
                                .font(.title2)
                            Text("\(value)").font(.caption.bold())
                        }
                        .foregroundStyle(energy == value ? Color.black : .primary)
                        .frame(maxWidth: .infinity).padding(.vertical, 13)
                        .background(energy == value ? RunStyle.orange : Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain).accessibilityLabel("Energy \(value) of 5")
                    .accessibilityAddTraits(energy == value ? .isSelected : [])
                }
            }
            HStack { Text("Running low"); Spacer(); Text("Ready to go") }
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private var safetySection: some View {
        Section("Before you move") {
            Toggle("Recent chest discomfort, fainting, dizziness, or unusual shortness of breath?", isOn: $warnings)
            if warnings {
                Label("Pause exercise and seek medical advice before your next workout.", systemImage: "exclamationmark.heart")
                    .foregroundStyle(RunStyle.orange)
                Text("If symptoms are happening now, severe, or include chest pain, contact local emergency services immediately. Do not use this app to decide whether symptoms are safe.")
                    .font(.footnote)
            }
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        if let checkIn = store.currentCheckIn {
            energy = checkIn.energy; recovery = checkIn.recovery
            restingHR = checkIn.restingHR; warnings = checkIn.warningSymptoms; note = checkIn.note
        } else { restingHR = store.profile.restingHR }
    }

    private func save() {
        let checkIn = WeeklyCheckIn(date: Date(), energy: energy, recovery: recovery,
            restingHR: restingHR, warningSymptoms: warnings, note: note)
        if store.saveCheckIn(checkIn) { dismiss() }
    }
}
