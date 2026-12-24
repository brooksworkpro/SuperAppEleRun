import SwiftUI

enum MeasurementField: String, Identifiable {
    case age = "Age", height = "Height", weight = "Weight", waist = "Waist", heart = "Resting heart rate", pressure = "Blood pressure", elevation = "Home elevation"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .age: "calendar"
        case .height: "ruler"
        case .weight: "scalemass"
        case .waist: "slider.vertical.3"
        case .heart: "heart"
        case .pressure: "waveform.path.ecg"
        case .elevation: "mountain.2"
        }
    }
    static let fields: [MeasurementField] = [.age, .height, .weight, .waist, .heart, .pressure, .elevation]
}

struct MeasurementsView: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var selected: MeasurementField?
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Edit here. Choose shared readings in You → Apple Health.")
                    .font(.subheadline).foregroundStyle(.secondary).padding(.vertical, 14)
                SettingsGroup {
                    ForEach(MeasurementField.fields) { field in
                        Button { selected = field } label: {
                            VStack(alignment: .leading, spacing: Space.x4) {
                                SettingsRow(title: field.rawValue,
                                    detail: typeSize.isAccessibilitySize ? nil : value(field), icon: field.symbol, chevron: true)
                                if typeSize.isAccessibilitySize {
                                    Text(value(field)).font(RunType.subheadline).foregroundStyle(RunStyle.secondaryText)
                                        .padding(.leading, 42)
                                }
                                Text(sourceLabel(field)).font(RunType.caption).foregroundStyle(RunStyle.secondaryText)
                                    .padding(.leading, 42).padding(.bottom, Space.x8)
                            }
                        }.buttonStyle(.feedbackPlain)
                        if field != MeasurementField.fields.last { Divider().overlay(RunStyle.hairline(scheme)) }
                    }
                }
                Text("Estimates use age, waist, resting pulse, and exercise habits. Edit habits in your profile, at the top of You.")
                    .font(.caption).foregroundStyle(.secondary).padding(.top, 10)
            }.padding(20)
        }.emberScreen().navigationTitle("My measurements").navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
            .sheet(item: $selected) { MeasurementEditor(field: $0) }
    }
    private func sourceLabel(_ field: MeasurementField) -> String {
        if field == .age, store.healthBirthDate != nil { return "Apple Health · date of birth" }
        return field == .pressure && store.bloodPressure == "—" ? "Add it here or at your check-in" : "Entered by you"
    }
    private func value(_ field: MeasurementField) -> String {
        switch field {
        case .age: "\(store.profile.age) years"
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
    @State private var validationAttempt = 0
    @State private var invalidMeasurements: Set<String> = []
    @State private var loaded = false
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: RunStyle.sectionSpacing) {
                    IconBubble(symbol: field.symbol)
                    if field == .pressure { pressureFields } else { stepper }
                    if field != .elevation {
                        Text(field == .heart ? "Baseline resting pulse. Check-in readings stay in your history." : "EleRun uses this manual entry.")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    if let validation { FormErrorMessage(message: validation, attempt: validationAttempt) }
                }.padding(24)
            }.scrollToFormError(attempt: validationAttempt)
                .navigationTitle(field.rawValue).navigationBarTitleDisplayMode(.inline)
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    PrimaryButton(title: "Save measurement", symbol: "checkmark", action: save)
                        .disabled(!invalidMeasurements.isEmpty)
                        .measurementSaveHint(invalid: !invalidMeasurements.isEmpty)
                        .padding(.horizontal, 20).padding(.vertical, 12)
                        .background { CanvasBarBackground() }
                }
                .scrollDismissesKeyboard(.interactively)
                .toolbar { ToolbarItem(placement: .topBarLeading) { AppBackButton() } }
                .onPreferenceChange(InvalidMeasurementsKey.self) { invalidMeasurements = $0 }
                .onAppear(perform: load)
        }.emberScreen().presentationDetents([.medium, .large])
    }
    private var stepper: some View {
        MeasurementStepper(title: field.rawValue, value: $number, range: range, step: step, input: input)
    }
    private var pressureFields: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Blood pressure").font(RunType.headline)
            HStack(alignment: .bottom, spacing: 12) {
                pressureInput("Systolic", text: $systolic)
                pressureInput("Diastolic", text: $diastolic)
            }
            Text("Enter your cuff reading.").font(.caption).foregroundStyle(.secondary)
        }
    }
    private func pressureInput(_ title: String, text: Binding<String>) -> some View {
        MeasurementNumberInput(title: title, text: text, unit: "mmHg",
            error: validation?.hasPrefix("Check the reading") == true ? validation : nil)
    }
    private var range: ClosedRange<Double> {
        switch field {
        case .age: 1...120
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
        case .age, .pressure: return .number
        case .height: return .height(units)
        case .weight: return .weight(units)
        case .waist: return .waist(units)
        case .heart: return .pulse
        case .elevation: return .elevation(units)
        }
    }
    private func load() {
        guard !loaded else { return }
        loaded = true
        switch field {
        case .age: number = Double(store.profile.age)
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
        validation = nil
        defer { if validation != nil { validationAttempt += 1 } }
        var profile = store.profile
        switch field {
        case .age: profile.age = Int(number)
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
        if store.saveProfile(profile, startFresh: false, ageWasEdited: field == .age) { dismiss() }
        else { validation = store.errorMessage ?? "Your measurement could not be saved. Try again." }
    }
}
