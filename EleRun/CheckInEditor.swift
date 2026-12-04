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
                VStack(alignment: .leading, spacing: RunStyle.sectionSpacing) {
                    introduction
                    ratings
                    optionalMeasurements
                }.padding(20).padding(.bottom, 20)
            }.background(RunStyle.canvas(scheme))
                .safeAreaInset(edge: .bottom, spacing: 0) { saveAction }
                .scrollDismissesKeyboard(.interactively)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .topBarLeading) { AppBackButton() } }
                .onPreferenceChange(InvalidMeasurementsKey.self) { invalidMeasurements = $0 }
                .onAppear(perform: load)
        }
    }
    private var saveAction: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let validation { Text(validation).font(.caption).foregroundStyle(.red) }
            PrimaryButton(title: store.currentCheckIn == nil ? "Save check-in" : "Update check-in", minimumHeight: 64, action: save)
                .disabled(!invalidMeasurements.isEmpty)
        }.padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 12)
            .background(.ultraThinMaterial)
            .overlay(alignment: .top) { Divider() }
    }

    private var introduction: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Weekly check-in").font(.caption.weight(.semibold)).tracking(1.4).foregroundStyle(RunStyle.orange)
            Text("How was your week?").font(.largeTitle.bold()).tracking(-0.6)
        }
    }
    private var ratings: some View {
        VStack(spacing: 22) {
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
        VStack(alignment: .leading, spacing: 20) {
            Eyebrow(text: "Measurements (optional)")
            VStack(spacing: 20) {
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
                    HStack(alignment: .bottom, spacing: 12) {
                        pressureInput("Systolic", text: $systolic)
                        pressureInput("Diastolic", text: $diastolic)
                    }
                    Text("mmHg").font(.caption).foregroundStyle(.secondary)
                }
            }.runCard()
            MeasurementStepper(title: "Resting heart rate", value: Binding(get: { Double(restingHR) }, set: { restingHR = Int($0.rounded()) }), range: 35...150, step: 1, input: .pulse)
            VStack(alignment: .leading, spacing: 16) {
                Text("Recovery").font(.headline)
                Picker("Recovery", selection: $recovery.selectionFeedback()) {
                    ForEach(["Fresh", "Okay", "Tired"], id: \.self) { Text($0).tag($0) }
                }.pickerStyle(.segmented)
            }.runCard()
        }
    }
    private func pressureInput(_ title: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.caption.weight(.medium)).foregroundStyle(.secondary)
            TextField(title, text: text)
                .keyboardType(.numberPad).font(.title2.weight(.semibold)).monospacedDigit()
                .accessibilityLabel(title)
                .padding(.horizontal, 12).frame(minHeight: 56)
                .background(RunStyle.raised(scheme), in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(RunStyle.hairline(scheme), lineWidth: 1))
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        weight = store.profile.weightKG; waist = store.profile.waistInches; restingHR = store.profile.restingHR
        guard let check = store.currentCheckIn else { return }
        overall = check.overall ?? 3; energy = check.energy; sleep = check.sleep ?? 3; mood = check.mood ?? 3
        restingHR = check.restingHR; recovery = check.recovery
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
                validation = "Check the blood pressure number."; return
            }
        }
        // Keep existing notes and legacy flags even though their inputs are no longer shown.
        var check = store.currentCheckIn ?? WeeklyCheckIn(date: Date(), energy: energy, recovery: recovery,
            restingHR: restingHR, warningSymptoms: false, note: "")
        check.energy = energy; check.recovery = recovery; check.restingHR = restingHR
        check.overall = overall; check.sleep = sleep; check.mood = mood
        check.weightKG = addWeight ? weight : nil; check.waistInches = addWaist ? waist : nil
        check.systolic = addPressure ? s : nil; check.diastolic = addPressure ? d : nil
        if store.safetyHold,
           let latest = store.state.checkIns.filter({ $0.date <= .now }).max(by: { $0.date < $1.date }) {
            // A new week must not silently clear a previously recorded hold.
            check.warningSymptoms = true
            check.chestPain = latest.chestPain
            check.dizziness = latest.dizziness
            check.movementPain = latest.movementPain
        }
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
            HStack(spacing: 8) {
                ForEach(1...5, id: \.self) { number in
                    Button { value = number } label: {
                        Circle().fill(number <= value ? RunStyle.orange : Color.primary.opacity(0.1)).frame(width: 24, height: 24)
                            .frame(maxWidth: .infinity, minHeight: 56)
                    }.buttonStyle(.feedbackPlain).accessibilityLabel("\(title): \(number) of 5").accessibilityAddTraits(number == value ? .isSelected : [])
                }
            }
            HStack {
                Text(low)
                Spacer()
                Text(high)
            }.font(.caption).foregroundStyle(.secondary)
        }
    }
}
