import SwiftUI

enum MeasurementField: String, Identifiable {
    case height = "Height", weight = "Weight", waist = "Waist", heart = "Resting heart rate", pressure = "Blood pressure", elevation = "Home elevation"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .height: "ruler"
        case .weight: "scalemass"
        case .waist: "slider.vertical.3"
        case .heart: "heart"
        case .pressure: "waveform.path.ecg"
        case .elevation: "mountain.2"
        }
    }
    static let fields: [MeasurementField] = [.height, .weight, .waist, .heart, .pressure, .elevation]
}

struct MeasurementsView: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @State private var selected: MeasurementField?
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Edit your measurements here. You can choose to use individual readings from Apple Health in You → Apple Health.")
                    .font(.subheadline).foregroundStyle(.secondary).padding(.vertical, 14)
                ForEach(MeasurementField.fields) { field in
                    Button { selected = field } label: { row(field) }.buttonStyle(.feedbackPlain)
                }
                Text("Age, waist, resting pulse and exercise habits are used for the automatic fitness estimate. Edit exercise habits in My profile. Height, weight and elevation are saved for your records, not used to adjust this estimate.")
                    .font(.caption).foregroundStyle(.secondary).padding(.top, 10)
            }.padding(20)
        }.background(RunStyle.canvas(scheme)).navigationTitle("My measurements").navigationBarTitleDisplayMode(.inline)
            .sheet(item: $selected) { MeasurementEditor(field: $0) }
    }
    private func row(_ field: MeasurementField) -> some View {
        HStack(spacing: 13) {
            IconBubble(symbol: field.symbol)
            VStack(alignment: .leading, spacing: 4) {
                Text(field.rawValue).font(.headline)
                Text(field == .pressure && store.bloodPressure == "—" ? "Add it here or at your check-in" : "Entered by you")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 3)
            Text(value(field)).font(.subheadline.weight(.semibold)).monospacedDigit()
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
        }.runCard()
    }
    private func value(_ field: MeasurementField) -> String {
        switch field {
        case .height: store.preferences.units.height(store.profile.heightCM)
        case .weight: store.preferences.units.weight(store.profile.weightKG)
        case .waist: store.preferences.units.waist(store.profile.waistInches)
        case .heart: "\(store.profile.restingHR) bpm"
        case .pressure: store.bloodPressure == "—" ? "Not set" : store.bloodPressure
        case .elevation: store.preferences.units.elevation(store.profile.homeElevationM)
        }
    }
}

struct MeasurementEditor: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    let field: MeasurementField
    @State private var number = 0.0
    @State private var systolic = ""
    @State private var diastolic = ""
    @State private var validation: String?
    @State private var invalidMeasurements: Set<String> = []
    @State private var loaded = false
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    IconBubble(symbol: field.symbol)
                    if field == .pressure { pressureFields } else { stepper }
                    Text(field == .heart ? "This is your baseline resting heart rate. Individual check-in readings stay in your check-in history." : "Your manual entry is the value EleRun will use. You can return to update it anytime.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    if field == .elevation { Text("No altitude correction is applied to fitness age; a reliable individual correction needs more evidence.").font(.caption).foregroundStyle(.secondary) }
                    if let validation { Text(validation).font(.caption).foregroundStyle(.red) }
                }.padding(24)
            }.background(RunStyle.canvas(scheme)).navigationTitle(field.rawValue).navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save", action: save).bold().disabled(!invalidMeasurements.isEmpty)
                    }
                }
                .onPreferenceChange(InvalidMeasurementsKey.self) { invalidMeasurements = $0 }
                .onAppear(perform: load)
        }.presentationDetents([.medium, .large])
    }
    private var stepper: some View {
        MeasurementStepper(title: field.rawValue, value: $number, range: range, step: step, input: input)
    }
    private var pressureFields: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Blood pressure · mmHg").font(.headline)
            HStack {
                TextField("Systolic", text: $systolic)
                Text("/").foregroundStyle(.secondary)
                TextField("Diastolic", text: $diastolic)
            }.font(.title2).keyboardType(.numberPad).padding(18).background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 16))
            Text("Enter the reading from your cuff. EleRun does not measure or diagnose blood pressure.").font(.caption).foregroundStyle(.secondary)
        }
    }
    private var range: ClosedRange<Double> {
        switch field {
        case .height: 100...230
        case .weight: 30...350
        case .waist: 18...80
        case .heart: 35...130
        case .elevation: -450...6000
        case .pressure: 0...300
        }
    }
    private var step: Double {
        switch field {
        case .waist: store.preferences.units == .imperial ? 0.5 : 0.5 / 2.54
        case .height: store.preferences.units == .imperial ? 2.54 : 1
        case .weight: store.preferences.units == .imperial ? 0.45359237 : 0.5
        case .elevation: store.preferences.units == .imperial ? 30.48 : 10
        default: 1
        }
    }
    private var input: MeasurementInput {
        let units = store.preferences.units
        switch field {
        case .height: return .height(units)
        case .weight: return .weight(units)
        case .waist: return .waist(units)
        case .heart: return .pulse
        case .elevation: return .elevation(units)
        case .pressure: return .number
        }
    }
    private func load() {
        guard !loaded else { return }
        loaded = true
        switch field {
        case .height: number = store.profile.heightCM
        case .weight: number = store.profile.weightKG
        case .waist: number = store.profile.waistInches
        case .heart: number = Double(store.profile.restingHR)
        case .elevation: number = store.profile.homeElevationM
        case .pressure:
            systolic = store.profile.systolic.map(String.init) ?? ""
            diastolic = store.profile.diastolic.map(String.init) ?? ""
        }
    }
    private func save() {
        guard invalidMeasurements.isEmpty else { return }
        var profile = store.profile
        switch field {
        case .height: profile.heightCM = number
        case .weight: profile.weightKG = number
        case .waist: profile.waistInches = number
        case .heart: profile.restingHR = Int(number)
        case .elevation: profile.homeElevationM = number
        case .pressure:
            guard let s = Int(systolic), let d = Int(diastolic), (60...260).contains(s), (30...160).contains(d), s > d else {
                validation = "Check the reading: systolic 60–260, diastolic 30–160, with systolic higher."; return
            }
            profile.systolic = s; profile.diastolic = d
        }
        if store.saveProfile(profile, startFresh: false) { dismiss() }
    }
}
