import SwiftUI

struct FitnessView: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var showEntry = false
    @State private var showMeasurements = false
    @State private var showScience = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 12) {
                        Image(systemName: "heart.circle.fill").font(.system(size: 46)).foregroundStyle(RunStyle.orange)
                        Text("Your fitness estimate").font(.title2.bold())
                        Text("EleRun can estimate aerobic fitness from your profile. You do not need a VO₂max result. Cardio age compares that value with study averages; it is not the age of your heart.")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }.padding(.vertical, 10)
                }
                Section { FitnessProgressCard().listRowInsets(EdgeInsets()).listRowBackground(Color.clear) }
                Section("Your current estimate") {
                    LabeledContent("Estimated cardio age", value: store.cardioAge.map { FitnessScience.ageLabel($0) + " years" } ?? "Complete your profile")
                    LabeledContent("Your age", value: "\(store.profile.age) years")
                    if let vo2 = store.currentVO2 {
                        LabeledContent(store.isProfileEstimate ? "Estimated VO₂peak" : "VO₂max result", value: String(format: "%.1f mL/kg/min", vo2))
                    }
                    LabeledContent("Based on", value: store.fitnessSourceLabel)
                    Button("Edit profile & exercise habits") { showMeasurements = true }
                    Button("Add a VO₂max result (optional)") { showEntry = true }
                }
                Section {
                    Text("Profile estimates update when you change your details. They are approximate and are not used as test results or fitness milestones. If you have a lab, field-test or wearable result, you can add it instead.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Button("Read the method & research") { showScience = true }
                }
                Section(store.state.fitnessResults.isEmpty ? "Available fitness results" : "Your fitness results · swipe to delete") {
                    if store.fitnessResults.isEmpty {
                        Text("No test results saved. Your profile estimate can still appear above; add a test or wearable result only if you have one.")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    ForEach(store.fitnessResults.reversed()) { result in
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text("\(result.vo2max, specifier: "%.1f") VO₂max").font(.headline)
                                Spacer()
                                Text(result.date, style: .date).font(.caption).foregroundStyle(.secondary)
                            }
                            Text(result.source).font(.caption).foregroundStyle(.secondary)
                            Text("mL/kg/min · estimated fitness age \(FitnessScience.ageLabel(FitnessScience.cardioAge(vo2max: result.vo2max, sex: store.profile.referenceSex)))")
                                .font(.caption2).foregroundStyle(.secondary)
                        }.padding(.vertical, 4)
                        .swipeActions {
                            if store.state.fitnessResults.contains(where: { $0.id == result.id }) {
                                Button("Delete", role: .destructive) { store.deleteFitness(result.id) }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Fitness check").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .sheet(isPresented: $showEntry) { FitnessEntryView() }
            .sheet(isPresented: $showMeasurements) { ProfileEditor(startFresh: false) }
            .sheet(isPresented: $showScience) { ScienceView() }
        }
    }
}

struct FitnessEntryView: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var value = ""
    @State private var source = "Laboratory test"
    @State private var date = Date()
    @State private var validation: String?
    @State private var milestone: FitnessMilestone?

    var body: some View {
        NavigationStack {
            Form {
                Section("Your result") {
                    TextField("VO₂max · mL/kg/min", text: $value).keyboardType(.decimalPad)
                    Picker("Result source", selection: $source) {
                        Text("Laboratory test").tag("Laboratory test")
                        Text("Field-test estimate").tag("Field-test estimate")
                        Text("Wearable estimate").tag("Wearable estimate")
                    }
                    DatePicker("Test date", selection: $date, in: ...Date(), displayedComponents: .date)
                }
                Section {
                    Text("If you have an existing VO₂max result from a lab, fitness test or wearable, enter the reported value here. Do not enter a run time or distance in this field. Adding a result is optional.")
                    Text("Cardio age compares your value with study averages. It is not a medical age measurement. The comparison stops at ≤25 and 75+ rather than extending beyond the reference values.")
                }.font(.footnote).foregroundStyle(.secondary)
                if store.state.isDemo {
                    Section { Text("You're editing the sample journey. To start your own journal, use Make it yours on Today.").font(.footnote) }
                }
                if let validation { Section { Text(validation).foregroundStyle(.red) } }
            }
            .navigationTitle("Add fitness result").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).bold() }
            }
            .sheet(item: $milestone, onDismiss: { dismiss() }) { FitnessMilestoneView(milestone: $0) }
        }
    }

    private func save() {
        let number = Double(value.replacingOccurrences(of: ",", with: "."))
        guard let number, number.isFinite, (10...90).contains(number) else {
            validation = "Enter a VO₂max result between 10 and 90 mL/kg/min."; return
        }
        let result = FitnessResult(date: date, vo2max: number, source: source)
        if store.saveFitness(result) {
            if let pending = store.state.fitnessJourney?.pending, pending.id == result.id {
                milestone = pending
            } else { dismiss() }
        } else { validation = store.errorMessage ?? "Your result could not be saved. Please try again." }
    }
}
