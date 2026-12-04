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
                    Text("You don’t need a test. Your profile estimate works if you don’t have one.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Fitness").navigationBarTitleDisplayMode(.inline)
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
                        Text("Test your fitness.").font(.title.bold())
                    }
                }
                Text("Do a walk, jog, or run test. EleRun times it and estimates your VO₂max.")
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
        footer: { Text("Use a measured outdoor course. GPS is optional.") }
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
            Text("A finished test can replace your profile estimate. It’s still an estimate.")
                .font(.footnote).foregroundStyle(.secondary)
            Button("Edit profile & exercise habits") { sheet = .profile }
        }
    }
    private var results: some View {
        Section {
            if store.fitnessResults.isEmpty {
                Text("No tests yet. Pick one above or keep using your profile estimate.")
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
        } header: { Text("Saved results") }
        footer: { Text("Tap a result for details.") }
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
                    Section { Text("From an existing result or Apple Health. EleRun has no test details.").font(.subheadline).foregroundStyle(.secondary) }
                }
                Section { Text("Tests and wearables estimate fitness. Labs measure oxygen use. Compare results from the same method.").font(.footnote).foregroundStyle(.secondary) }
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
                    Text("Only enter a VO₂max number you already have from a lab, test, or wearable.")
                    Text("Cardio age compares your number to study averages. It’s not your real age.")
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
            validation = "Enter the test name."; return
        }
        let result = FitnessResult(date: date, vo2max: number, source: source == "Field-test estimate" ? "External field test · \(name)" : source)
        if store.saveFitness(result) {
            if let pending = store.state.fitnessJourney?.pending, pending.id == result.id { milestone = pending }
            else { dismiss() }
        } else { validation = store.errorMessage ?? "Your result could not be saved. Please try again." }
    }
}
