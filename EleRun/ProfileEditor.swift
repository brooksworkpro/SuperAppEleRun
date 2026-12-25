import SwiftUI

struct ProfileEditor: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    let startFresh: Bool
    @State private var draft = RunnerProfile.fresh
    @State private var loaded = false
    @State private var validation: String?
    @State private var validationSection: ValidationSection?
    @State private var validationAttempt = 0
    @AccessibilityFocusState(for: .voiceOver) private var accessibilityFocus: ErrorFocus?
    private enum ErrorFocus: Hashable { case message, name }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private enum ValidationSection: Hashable { case top, name, measurements, exercise }
    @State private var habits = ExerciseHabits()
    @State private var invalidMeasurements: Set<String> = []
    @State private var ageWasEdited = false
    private var ageBinding: Binding<Double> {
        Binding(get: { Double(draft.age) }, set: {
            ageWasEdited = true
            draft.age = Int($0.rounded())
            draft.ageSetAt = .now
        })
    }
    private var units: RunUnits { store.preferences.units }
    private var estimateProfile: RunnerProfile {
        var profile = draft
        profile.exerciseHabits = habits
        return profile
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView { formContent }
                    .emberScreen()
                    .navigationTitle(startFresh ? "Make it yours" : "Profile")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) { AppBackButton() }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Save", action: save).bold().disabled(!invalidMeasurements.isEmpty)
                                .measurementSaveHint(invalid: !invalidMeasurements.isEmpty)
                        }
                    }
                    .onPreferenceChange(InvalidMeasurementsKey.self) { invalidMeasurements = $0 }
                    .onAppear(perform: load)
                    .task(id: validationAttempt) {
                        guard validationAttempt > 0, let validationSection else { return }
                        accessibilityFocus = nil
                        do { try await Task.sleep(for: .milliseconds(30)) } catch { return }
                        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
                            proxy.scrollTo(validationSection, anchor: .center)
                        }
                        do { try await Task.sleep(for: .milliseconds(350)) } catch { return }
                        accessibilityFocus = .message
                        if validationSection == .name {
                            do { try await Task.sleep(for: .seconds(2.5)) } catch { return }
                            accessibilityFocus = .name
                        }
                    }
            }
        }
    }
    private var formContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            if startFresh { introduction }
            validationMessage(at: .top)
            nameAndReference
            validationMessage(at: .measurements)
            measurementCards
            ExerciseHabitsEditor(habits: $habits)
            validationMessage(at: .exercise)
            ProfileEstimatePreview(profile: estimateProfile,
                unansweredExerciseMessage: "Answer the exercise questions above to see your estimate.")
            schedule
            Text("Your entries take priority. Choose shared readings in You → Apple Health.")
                .font(.caption).foregroundStyle(.secondary).padding(.top, 8)
        }.padding(20).padding(.bottom, 20)
    }
    @ViewBuilder private func validationMessage(at section: ValidationSection) -> some View {
        if validationSection == section, let validation {
            let message = section == .exercise ? "Answer the exercise questions above to save." : validation
            Text(message).font(.callout).foregroundStyle(.red)
                .id(section).accessibilityIdentifier("profile.validation")
                .accessibilityFocused($accessibilityFocus, equals: .message)
        }
    }
    private func showValidation(_ message: String, at section: ValidationSection) {
        validation = message
        validationSection = section
        validationAttempt += 1
    }
    private var introduction: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Set up your profile").font(.title2.bold())
            Text("Add your name, age, and measurements. Saving removes sample workouts and fitness results.")
                .font(.subheadline).foregroundStyle(.secondary)
        }.padding(.bottom, 10)
    }
    private var nameAndReference: some View {
        VStack(alignment: .leading, spacing: 14) {
            TextField("Your first name", text: $draft.name).textContentType(.givenName)
                .accessibilityLabel("Your first name")
                .accessibilityIdentifier("profile.firstName")
                .accessibilityFocused($accessibilityFocus, equals: .name)
                .formFieldError(draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && validationSection == .name ? validation : nil, value: draft.name)
                .font(RunType.body).emberCard()
            validationMessage(at: .name)
            Picker("Fitness comparison group", selection: $draft.referenceSex.selectionFeedback()) {
                ForEach(ReferenceSex.allCases.reversed()) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented)
        }
    }
    private var measurementCards: some View {
        VStack(spacing: 14) {
            MeasurementStepper(title: "Age", value: ageBinding, range: 1...120, step: 1)
            MeasurementStepper(title: "Height", value: $draft.heightCM, range: 100...230,
                               step: units == .imperial ? 2.54 : 1, input: .height(units))
            MeasurementStepper(title: "Weight", value: $draft.weightKG, range: 30...350,
                               step: units == .imperial ? 0.45359237 : 1, input: .weight(units))
            MeasurementStepper(title: "Waist", value: $draft.waistInches, range: 18...80,
                               step: units == .imperial ? 0.5 : 0.5 / 2.54, input: .waist(units))
            MeasurementStepper(title: "Resting heart rate", value: intBinding($draft.restingHR), range: 35...130, step: 1,
                               input: .pulse, detail: "Your manually entered baseline")
        }
    }
    private var schedule: some View {
        VStack(alignment: .leading, spacing: 18) {
            Eyebrow(text: "Workout days")
            HStack(spacing: 6) {
                ForEach([2, 3, 4, 5, 6, 7, 1], id: \.self) { day in dayButton(day) }
            }
            Eyebrow(text: "Time per session").padding(.top, 6)
            Picker("Time per session", selection: Binding(get: { draft.sessionMinutes ?? 20 }, set: { draft.sessionMinutes = $0 }).selectionFeedback()) {
                ForEach([20, 30, 45, 60], id: \.self) { Text("\($0)m").tag($0) }
            }.pickerStyle(.segmented)
            Text("Choose your days and session length. Take extra rest when needed.")
                .font(.caption).foregroundStyle(.secondary)
        }.padding(.top, 14)
    }
    private func dayButton(_ day: Int) -> some View {
        let selected = (draft.runDays ?? [2, 4, 6]).contains(day)
        return Button {
            var days = draft.runDays ?? [2, 4, 6]
            if selected { days.removeAll { $0 == day } } else { days.append(day) }
            draft.runDays = days
        } label: {
            Text(Calendar.current.veryShortWeekdaySymbols[day - 1]).font(RunType.footnote)
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(selected ? RunStyle.canvas(scheme) : RunStyle.primaryText)
                .background(selected ? RunStyle.primaryText : RunStyle.elevated, in: Circle())
                .overlay(Circle().strokeBorder(selected ? .clear : RunStyle.hairline(scheme), lineWidth: 1))
        }.buttonStyle(.feedbackPlain).accessibilityLabel(Calendar.current.weekdaySymbols[day - 1])
            .accessibilityAddTraits(selected ? .isSelected : [])
    }
    private func intBinding(_ value: Binding<Int>) -> Binding<Double> {
        Binding(get: { Double(value.wrappedValue) }, set: { value.wrappedValue = Int($0.rounded()) })
    }
    private func load() {
        guard !loaded else { return }
        draft = startFresh ? .fresh : store.profile
        if store.state.isDemo, draft.name == "Alex" { draft.name = "" }
        habits = draft.exerciseHabits ?? ExerciseHabits()
        loaded = true
    }
    private func save() {
        guard invalidMeasurements.isEmpty else { return }
        draft.name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !draft.name.isEmpty else { showValidation("Please enter your first name.", at: .name); return }
        guard draft.hasBasicInfo else { showValidation("Please check your measurements.", at: .measurements); return }
        draft.exerciseHabits = habits
        if startFresh, ProfileFitnessEstimate.vo2peak(draft) == nil {
            let section: ValidationSection = draft.exerciseHabits?.index == nil ? .exercise : .measurements
            showValidation(ProfileFitnessEstimate.unavailableReason(draft), at: section)
            return
        }
        if store.saveProfile(draft, startFresh: startFresh, ageWasEdited: ageWasEdited) { dismiss() }
        else { showValidation(store.errorMessage ?? "Your profile could not be saved. Please try again.", at: .top) }
    }
}

