import SwiftUI

struct CheckInEditor: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @State private var overall = 3
    @State private var energy = 3
    @State private var sleep = 3
    @State private var mood = 3
    @State private var restingHR = 65
    @State private var recovery = "Okay"
    @State private var chest = false
    @State private var dizzy = false
    @State private var pain = false
    @State private var note = ""
    @State private var addWeight = false
    @State private var addWaist = false
    @State private var addPressure = false
    @State private var weight = 70.0
    @State private var waist = 32.0
    @State private var systolic = ""
    @State private var diastolic = ""
    @State private var validation: String?
    @State private var loaded = false
    @State private var invalidMeasurements: Set<String> = []

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    introduction
                    ratings
                    optionalMeasurements
                    safety
                    TextField("Anything else we should know?", text: $note, axis: .vertical)
                        .lineLimit(2...5).padding(18).background(RunStyle.card(scheme), in: RoundedRectangle(cornerRadius: 20))
                    if let validation { Text(validation).font(.caption).foregroundStyle(.red) }
                    PrimaryButton(title: store.currentCheckIn == nil ? "Save check-in" : "Update check-in", action: save)
                        .disabled(!invalidMeasurements.isEmpty)
                }.padding(20).padding(.bottom, 20)
            }.background(RunStyle.canvas(scheme))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
                .onPreferenceChange(InvalidMeasurementsKey.self) { invalidMeasurements = $0 }
                .onAppear(perform: load)
        }
    }
    private var introduction: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("WEEKLY CHECK-IN · ABOUT A MINUTE").font(.caption.weight(.semibold)).tracking(1.4).foregroundStyle(RunStyle.orange)
            Text("How was your week?").font(.largeTitle.bold()).tracking(-0.6)
            Text("A moment to listen to your body.").font(.subheadline).foregroundStyle(.secondary)
        }
    }
    private var ratings: some View {
        VStack(spacing: 18) {
            DotRating(title: "Overall, I've felt good", low: "Rough", high: "Great", value: $overall)
            Divider()
            DotRating(title: "Energy", low: "Drained", high: "Full", value: $energy)
            Divider()
            DotRating(title: "Sleep", low: "Poor", high: "Rested", value: $sleep)
            Divider()
            DotRating(title: "Mood", low: "Low", high: "Bright", value: $mood)
        }.runCard()
    }
    private var optionalMeasurements: some View {
        VStack(alignment: .leading, spacing: 12) {
            Eyebrow(text: "Optional measurements")
            VStack(spacing: 14) {
                Toggle("Weight", isOn: $addWeight)
                if addWeight {
                    MeasurementStepper(title: "Weight", value: $weight, range: 30...350,
                        step: store.preferences.units == .imperial ? 0.45359237 : 1, input: .weight(store.preferences.units))
                }
                Divider()
                Toggle("Waist", isOn: $addWaist)
                if addWaist {
                    MeasurementStepper(title: "Waist", value: $waist, range: 18...80,
                        step: store.preferences.units == .imperial ? 0.5 : 0.5 / 2.54, input: .waist(store.preferences.units))
                }
                Divider()
                Toggle("Blood pressure", isOn: $addPressure)
                if addPressure {
                    HStack {
                        TextField("Systolic", text: $systolic)
                        Text("/")
                        TextField("Diastolic", text: $diastolic)
                        Text("mmHg").foregroundStyle(.secondary)
                    }.keyboardType(.numberPad)
                }
            }.runCard()
            MeasurementStepper(title: "Resting heart rate", value: Binding(get: { Double(restingHR) }, set: { restingHR = Int($0.rounded()) }), range: 35...150, step: 1, input: .pulse, detail: "Entered by you")
            Picker("Recovery", selection: $recovery.selectionFeedback()) {
                ForEach(["Fresh", "Okay", "Tired"], id: \.self) { Text($0).tag($0) }
            }.pickerStyle(.segmented)
        }
    }
    private var safety: some View {
        VStack(alignment: .leading, spacing: 14) {
            Eyebrow(text: "Anything we should know?")
            VStack(spacing: 16) {
                Toggle("Chest pain or pressure", isOn: $chest)
                Divider()
                Toggle("Dizziness or feeling faint", isOn: $dizzy)
                Divider()
                Toggle("Pain that changes how I move", isOn: $pain)
            }.runCard()
            if chest || dizzy || pain {
                Text("Pause exercise and seek medical advice before your next workout. If chest pain, faintness, or severe symptoms are happening now, call local emergency services. Do not use EleRun to decide whether symptoms are safe.")
                    .font(.callout).foregroundStyle(RunStyle.orange).padding(16).background(RunStyle.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: 20))
            }
        }
    }
    private func load() {
        guard !loaded else { return }
        loaded = true
        weight = store.profile.weightKG; waist = store.profile.waistInches; restingHR = store.profile.restingHR
        guard let check = store.currentCheckIn else { return }
        overall = check.overall ?? 3; energy = check.energy; sleep = check.sleep ?? 3; mood = check.mood ?? 3
        restingHR = check.restingHR; recovery = check.recovery; note = check.note
        chest = check.chestPain ?? check.warningSymptoms; dizzy = check.dizziness ?? false; pain = check.movementPain ?? false
        addWeight = check.weightKG != nil; weight = check.weightKG ?? weight
        addWaist = check.waistInches != nil; waist = check.waistInches ?? waist
        addPressure = check.systolic != nil && check.diastolic != nil
        systolic = check.systolic.map(String.init) ?? ""; diastolic = check.diastolic.map(String.init) ?? ""
    }
    private func save() {
        guard invalidMeasurements.isEmpty else { return }
        let s = Int(systolic); let d = Int(diastolic)
        if addPressure {
            guard let s, let d, (60...260).contains(s), (30...160).contains(d), s > d else {
                validation = "Please check the blood-pressure reading before saving."; return
            }
        }
        var check = WeeklyCheckIn(date: store.currentCheckIn?.date ?? Date(), energy: energy, recovery: recovery,
            restingHR: restingHR, warningSymptoms: chest || dizzy || pain, note: note)
        check.overall = overall; check.sleep = sleep; check.mood = mood
        check.weightKG = addWeight ? weight : nil; check.waistInches = addWaist ? waist : nil
        check.systolic = addPressure ? s : nil; check.diastolic = addPressure ? d : nil
        check.chestPain = chest; check.dizziness = dizzy; check.movementPain = pain
        if store.saveCheckIn(check) { dismiss() }
    }
}

struct DotRating: View {
    let title: String
    let low: String
    let high: String
    @Binding var value: Int
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.headline)
            HStack(spacing: 0) {
                Text(low).font(.caption2).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                ForEach(1...5, id: \.self) { number in
                    Button { value = number } label: {
                        Circle().fill(number <= value ? RunStyle.orange : Color.primary.opacity(0.1)).frame(width: 20, height: 20)
                            .frame(minWidth: 31, minHeight: 44)
                    }.buttonStyle(.feedbackPlain).accessibilityLabel("\(title): \(number) of 5").accessibilityAddTraits(number == value ? .isSelected : [])
                }
                Text(high).font(.caption2).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
    }
}
