import SwiftUI

struct ProfileEditor: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    let startFresh: Bool
    @State private var draft = RunnerProfile.fresh
    @State private var loaded = false
    @State private var validation: String?
    @State private var habits = ExerciseHabits()
    private var units: RunUnits { store.preferences.units }
    private var estimateProfile: RunnerProfile {
        var profile = draft
        profile.exerciseHabits = habits
        return profile
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if startFresh { introduction }
                    nameAndReference
                    measurementCards
                    ExerciseHabitsEditor(habits: $habits)
                    ProfileEstimatePreview(profile: estimateProfile)
                    schedule
                    Text("Your entries keep priority. You can optionally choose shared measurements in You → Apple Health.")
                        .font(.caption).foregroundStyle(.secondary).padding(.top, 8)
                    if let validation { Text(validation).font(.callout).foregroundStyle(.red) }
                }.padding(20).padding(.bottom, 20)
            }.background(RunStyle.canvas(scheme))
                .navigationTitle(startFresh ? "Make it yours" : "Profile")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).bold() }
                }.onAppear(perform: load)
        }
    }
    private var introduction: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Set up your profile").font(.title2.bold())
            Text("Saving starts your personal journal and removes the sample workouts and fitness results. Replace the starting measurements with your own.")
                .font(.subheadline).foregroundStyle(.secondary)
        }.padding(.bottom, 10)
    }
    private var nameAndReference: some View {
        VStack(alignment: .leading, spacing: 14) {
            TextField("First name", text: $draft.name).textContentType(.givenName)
                .font(.headline).padding(20).background(RunStyle.card(scheme), in: RoundedRectangle(cornerRadius: 22))
            Picker("Fitness comparison group", selection: $draft.referenceSex) {
                ForEach(ReferenceSex.allCases.reversed()) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented)
            Text("HUNT used separate male and female study groups. This choice selects the fitness equation and comparison, not your gender identity.")
                .font(.caption2).foregroundStyle(.secondary)
        }
    }
    private var measurementCards: some View {
        VStack(spacing: 14) {
            MeasurementStepper(title: "Age", value: intBinding($draft.age), range: 18...90, step: 1, display: "\(draft.age)")
            MeasurementStepper(title: "Height", value: $draft.heightCM, range: 100...230,
                               step: units == .imperial ? 2.54 : 1, display: units.height(draft.heightCM))
            MeasurementStepper(title: "Weight", value: $draft.weightKG, range: 30...350,
                               step: units == .imperial ? 0.45359237 : 0.5, display: units.weight(draft.weightKG))
            MeasurementStepper(title: "Waist", value: $draft.waistInches, range: 18...80, step: 0.5,
                               display: String(format: "%.1f in", draft.waistInches))
            MeasurementStepper(title: "Resting heart rate", value: intBinding($draft.restingHR), range: 35...130, step: 1,
                               display: "\(draft.restingHR) bpm", detail: "Your manually entered baseline")
        }
    }
    private var schedule: some View {
        VStack(alignment: .leading, spacing: 18) {
            Eyebrow(text: "Workout days")
            HStack(spacing: 6) {
                ForEach([2, 3, 4, 5, 6, 7, 1], id: \.self) { day in dayButton(day) }
            }
            Eyebrow(text: "Time per session").padding(.top, 6)
            Picker("Time per session", selection: Binding(get: { draft.sessionMinutes ?? 20 }, set: { draft.sessionMinutes = $0 })) {
                ForEach([20, 30, 45, 60], id: \.self) { Text("\($0)m").tag($0) }
            }.pickerStyle(.segmented)
            Text("Choose days and a length you can manage comfortably. You can repeat or shorten a session and take extra rest days.")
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
            Text(Calendar.current.veryShortWeekdaySymbols[day - 1]).font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 42)
                .foregroundStyle(selected ? .white : .primary)
                .background(selected ? RunStyle.orange : Color.primary.opacity(0.07), in: Circle())
        }.buttonStyle(.plain).accessibilityLabel(Calendar.current.weekdaySymbols[day - 1])
            .accessibilityAddTraits(selected ? .isSelected : [])
    }
    private func intBinding(_ value: Binding<Int>) -> Binding<Double> {
        Binding(get: { Double(value.wrappedValue) }, set: { value.wrappedValue = Int($0.rounded()) })
    }
    private func load() {
        guard !loaded else { return }
        draft = startFresh ? .fresh : store.profile
        habits = draft.exerciseHabits ?? ExerciseHabits()
        loaded = true
    }
    private func save() {
        draft.name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !draft.name.isEmpty else { validation = "Please enter your first name."; return }
        draft.exerciseHabits = habits
        if startFresh, (20...90).contains(draft.age), ProfileFitnessEstimate.vo2peak(draft) == nil {
            validation = ProfileFitnessEstimate.unavailableReason(draft)
            return
        }
        if store.saveProfile(draft, startFresh: startFresh) { dismiss() }
        else { validation = store.errorMessage ?? "Your profile could not be saved. Please try again." }
    }
}

struct MeasurementStepper: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let display: String
    var detail: String? = nil
    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.caption).foregroundStyle(.secondary)
                Text(display).font(.title2.weight(.semibold)).monospacedDigit().minimumScaleFactor(0.7)
                if let detail { Text(detail).font(.caption2).foregroundStyle(RunStyle.green) }
            }.frame(maxWidth: .infinity, alignment: .leading)
            control("minus", change: -step)
            control("plus", change: step)
        }.runCard()
    }
    private func control(_ symbol: String, change: Double) -> some View {
        Button {
            value = min(range.upperBound, max(range.lowerBound, ((value + change) * 1000000).rounded() / 1000000))
        } label: {
            Image(systemName: symbol).font(.title3.weight(.semibold)).foregroundStyle(.primary)
                .frame(width: 44, height: 44).background(.primary.opacity(0.065), in: Circle())
        }.buttonStyle(.plain).accessibilityLabel("\(change > 0 ? "Increase" : "Decrease") \(title)")
    }
}
