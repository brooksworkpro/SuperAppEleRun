import SwiftUI

private enum FitnessSheet: Identifiable {
    case test(FieldTestKind), external, profile, science, result(FitnessResult)
    var id: String {
        switch self {
        case .test(let kind): "test-\(kind.id)"
        case .external: "external"
        case .profile: "profile"
        case .science: "science"
        case .result(let result): "result-\(result.id)"
        }
    }
}

struct FitnessView: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var sheet: FitnessSheet?

    var body: some View {
        NavigationStack {
            List {
                introduction
                tests
                currentEstimate
                results
                Section("Other options") {
                    Button("Add an existing lab or wearable result") { sheet = .external }
                    Button("Read the methods & research") { sheet = .science }
                    Text("You do not have to test to use EleRun. Your profile estimate is the fallback when no fitness result or selected Health reading is available.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Fitness check").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .sheet(item: $sheet) { sheetContent($0) }
        }
    }
    private var introduction: some View {
        Section {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 14) {
                    Image(systemName: "figure.run.circle.fill").font(.system(size: 54)).foregroundStyle(RunStyle.orange)
                    VStack(alignment: .leading, spacing: 4) {
                        Eyebrow(text: "Guided field tests")
                        Text("Put your fitness\nto the test.").font(.title.bold())
                    }
                }
                Text("Complete a walk, jog or run test with EleRun’s timer. Review your performance, then calculate an estimated VO₂max—no need to know the number in advance.")
                    .font(.subheadline).foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    Label("Prepare", systemImage: "checklist")
                    Image(systemName: "chevron.right")
                    Label("Test", systemImage: "stopwatch")
                    Image(systemName: "chevron.right")
                    Text("Review")
                }.font(.caption.weight(.medium)).foregroundStyle(RunStyle.orange)
            }.padding(.vertical, 10)
        }
    }
    private var tests: some View {
        Section {
            ForEach(FieldTestKind.allCases) { kind in
                Button { sheet = .test(kind) } label: {
                    testRow(kind)
                }.buttonStyle(.feedbackPlain).accessibilityIdentifier("fitnessTest.choose.\(kind.rawValue)")
            }
        } header: { Text("Choose a test") }
        footer: { Text("Use a measured outdoor course. GPS can show progress, but it cannot verify a test distance. Each test has its own suitability checks and studied age range.") }
    }
    private func testRow(_ kind: FieldTestKind) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: kind.symbol).font(.title2).foregroundStyle(RunStyle.orange)
                .frame(width: 42, height: 48).background(RunStyle.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 14))
            VStack(alignment: .leading, spacing: 5) {
                Text(kind.title(units: store.preferences.units)).font(.headline)
                Text(kind.method).font(.caption.weight(.medium)).foregroundStyle(RunStyle.orange)
                Text(kind.subtitle).font(.subheadline).foregroundStyle(.secondary)
                Text(kind == .cooper ? "Male study group · ages 18–52 in EleRun" : kind == .rockport ? "Study ages 30–69" : "Study ages 18–29")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.tertiary).padding(.top, 6)
        }.padding(.vertical, 10)
    }
    private var currentEstimate: some View {
        Section("Your current estimate") {
            if let vo2 = store.currentVO2 {
                LabeledContent(store.isProfileEstimate ? "Profile VO₂peak estimate" : "Current VO₂max value", value: String(format: "%.0f mL/kg/min", vo2))
            }
            LabeledContent("Cardio-age comparison", value: store.cardioAge.map { FitnessScience.ageLabel($0) + " years" } ?? "Complete your profile")
            LabeledContent("Based on", value: store.fitnessSourceLabel)
            Text("A completed test can replace the profile estimate after you review and save it. It remains an estimate, not a measurement of oxygen use or your heart’s actual age.")
                .font(.footnote).foregroundStyle(.secondary)
            Button("Edit profile & exercise habits") { sheet = .profile }
        }
    }
    private var results: some View {
        Section {
            if store.fitnessResults.isEmpty {
                Text("No test results yet. Choose a suitable test above, or keep using the estimate from your profile.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(store.fitnessResults.reversed()) { result in
                Button { sheet = .result(result) } label: { resultRow(result) }
                    .buttonStyle(.feedbackPlain)
                    .swipeActions {
                        if store.state.fitnessResults.contains(where: { $0.id == result.id }) {
                            Button("Delete", role: .destructive) { store.deleteFitness(result.id) }
                        }
                    }
            }
        } header: { Text("Saved & available fitness results") }
        footer: { Text("Tap a result for its method and inputs. Different tests are not interchangeable; a change of method is not proof of improved fitness.") }
    }
    private func resultRow(_ result: FitnessResult) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(String(format: "%.0f", result.vo2max)).font(.title3.bold())
                Text("mL/kg/min").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Text(result.date, style: .date).font(.caption).foregroundStyle(.secondary)
            }
            Text(result.source).font(.caption).foregroundStyle(.secondary)
            if let test = result.fieldTest {
                Label("\(test.timeLabel) · view test inputs", systemImage: test.kind.symbol).font(.caption).foregroundStyle(RunStyle.orange)
            }
        }.padding(.vertical, 5)
    }
    @ViewBuilder private func sheetContent(_ destination: FitnessSheet) -> some View {
        switch destination {
        case .test(let kind): FieldTestFlowView(kind: kind)
        case .external: FitnessEntryView()
        case .profile: ProfileEditor(startFresh: store.state.isDemo)
        case .science: ScienceView()
        case .result(let result): FitnessResultDetailView(result: result)
        }
    }
}

private struct FitnessResultDetailView: View {
    @Environment(\.dismiss) private var dismiss
    let result: FitnessResult
    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(String(format: "%.0f", result.vo2max)).font(.system(size: 48, weight: .semibold, design: .rounded)).foregroundStyle(RunStyle.orange)
                    Text("VO₂max value · mL/kg/min").font(.subheadline)
                    Text(result.source)
                    LabeledContent("Date", value: result.date.formatted(date: .abbreviated, time: .shortened))
                }
                if let performance = result.fieldTest {
                    Section("Recorded test inputs") { FieldTestEvidenceView(performance: performance) }
                } else {
                    Section { Text("This value was entered from an existing result or shared by Apple Health. EleRun did not conduct this test and does not have its raw performance inputs.").font(.subheadline).foregroundStyle(.secondary) }
                }
                Section { Text("A field test or wearable estimates fitness; a lab test measures oxygen use. Test conditions and the method affect comparisons.").font(.footnote).foregroundStyle(.secondary) }
            }
            .navigationTitle("Fitness result").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

struct FitnessEntryView: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var value = ""
    @State private var source = "Laboratory test"
    @State private var methodName = ""
    @State private var date = Date()
    @State private var validation: String?
    @State private var milestone: FitnessMilestone?

    var body: some View {
        NavigationStack {
            Form {
                Section("An existing result") {
                    TextField("VO₂max · mL/kg/min", text: $value).keyboardType(.numberPad)
                    Picker("Result source", selection: $source.selectionFeedback()) {
                        Text("Laboratory test").tag("Laboratory test")
                        Text("Other field test").tag("Field-test estimate")
                        Text("Wearable estimate").tag("Wearable estimate")
                    }
                    if source == "Field-test estimate" { TextField("Test name / protocol", text: $methodName) }
                    DatePicker("Test date", selection: $date.selectionFeedback(), in: ...Date(), displayedComponents: .date)
                }
                Section {
                    Text("This is only for a VO₂max value already reported by a lab, test provider or wearable. To perform a test with EleRun, return to Fitness check and choose a walk, jog or run test. Do not enter a run time or distance here.")
                    Text("Cardio age is a comparison with study averages, not a medical age measurement. It stops at ≤25 and 75+ rather than extending beyond the reference values.")
                }.font(.footnote).foregroundStyle(.secondary)
                if store.state.isDemo {
                    Section { Text("You're editing the sample journal. To start your own, use Make it yours on Today.").font(.footnote) }
                }
                if let validation { Section { Text(validation).foregroundStyle(.red) } }
            }
            .navigationTitle("Add existing result").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).bold() }
            }
            .sheet(item: $milestone, onDismiss: { dismiss() }) { FitnessMilestoneView(milestone: $0) }
        }
    }
    private func save() {
        guard let number = Double(value), number.isFinite, number.rounded() == number, (10...90).contains(number) else {
            validation = "Enter a whole VO₂max result between 10 and 90 mL/kg/min."; return
        }
        let name = methodName.trimmingCharacters(in: .whitespacesAndNewlines)
        if source == "Field-test estimate", name.isEmpty {
            validation = "Enter the test’s name so results from different protocols are not treated as the same method."; return
        }
        let result = FitnessResult(date: date, vo2max: number, source: source == "Field-test estimate" ? "External field test · \(name)" : source)
        if store.saveFitness(result) {
            if let pending = store.state.fitnessJourney?.pending, pending.id == result.id { milestone = pending }
            else { dismiss() }
        } else { validation = store.errorMessage ?? "Your result could not be saved. Please try again." }
    }
}
