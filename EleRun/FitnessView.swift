import SwiftUI

private enum FitnessSheet: Identifiable {
    case external, profile
    var id: String {
        switch self {
        case .external: "external"
        case .profile: "profile"
        }
    }
}

private enum FitnessPage {
    case science, result(FitnessResult)
}

struct FitnessView: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var sheet: FitnessSheet?
    @State private var test: FieldTestKind?
    @State private var page: FitnessPage?

    var body: some View {
        List {
            introduction.emberSection()
            tests.emberSection()
            currentEstimate.emberSection()
            results.emberSection()
            otherOptions.emberSection()
        }
        .emberList()
        .navigationTitle("Fitness").navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .sheet(item: $sheet) { sheetContent($0) }
        .fullScreenCover(item: $test) { FieldTestFlowView(kind: $0) }
        .navigationPage(item: $page) { destination in
            switch destination {
            case .science: ScienceView()
            case .result(let result): FitnessResultDetailView(result: result)
            }
        }
        .emberScreen()
    }
    private var otherOptions: some View {
        Section("Other options") {
            Button { sheet = .external } label: {
                SettingsRow(title: "Add an existing lab or wearable result", icon: "plus", chevron: true)
            }.buttonStyle(.feedbackPlain)
            Button { page = .science } label: {
                SettingsRow(title: "Read the methods & research", icon: "book", chevron: true)
            }.buttonStyle(.feedbackPlain)
            Text("You can use your profile estimate without taking a test.")
                .font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
        }
    }
    private var introduction: some View {
        Section {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 14) {
                    IconBubble(symbol: "figure.run")
                    VStack(alignment: .leading, spacing: 4) {
                        Eyebrow(text: "Guided field tests")
                        Text("Test your fitness.").font(.title.bold())
                    }
                }
                Text("Do a timed walk, jog, or run test for a VO₂max estimate.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }.padding(.vertical, 10)
        }
    }
    private var tests: some View {
        Section {
            ForEach(FieldTestKind.allCases.filter { $0.eligibilityIssue(sex: store.profile.referenceSex) == nil }) { kind in
                Button { test = kind } label: {
                    testRow(kind)
                }.buttonStyle(.feedbackPlain).accessibilityIdentifier("fitnessTest.choose.\(kind.rawValue)")
            }
            if store.profile.referenceSex == .female {
                Text("12-minute run: no female-reference equation here; choose the one-mile walk or jog.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        } header: { Text("Choose a test") }
    }
    private func testRow(_ kind: FieldTestKind) -> some View {
        HStack(alignment: .top, spacing: 14) {
            IconBubble(symbol: kind.symbol)
            VStack(alignment: .leading, spacing: Space.x8) {
                Text(kind.title(units: store.preferences.units)).font(RunType.headline).foregroundStyle(RunStyle.primaryText)
                if kind == FieldTestKind.recommended(profileEstimate: store.profileVO2Estimate) {
                    Chip(title: store.profileVO2Estimate == nil ? "Suggested starting test" : "Suggested from your profile estimate")
                }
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
            LabeledContent("Based on", value: store.fitnessSourceLabel)
            if let date = store.fitnessReadingDate {
                LabeledContent("Reading date", value: date.formatted(date: .abbreviated, time: .shortened))
            }
            Button { sheet = .profile } label: {
                SettingsRow(title: "Edit profile & exercise habits", icon: "person", chevron: true)
            }.buttonStyle(.feedbackPlain)
        }
    }
    private var results: some View {
        Section {
            if store.fitnessResults.isEmpty {
                Text("No tests yet. Choose one or use your profile estimate.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(store.fitnessResults.reversed()) { result in
                Button { page = .result(result) } label: { resultRow(result) }
                    .buttonStyle(.feedbackPlain)
                    .swipeActions {
                        if store.state.fitnessResults.contains(where: { $0.id == result.id }) {
                            Button("Delete", role: .destructive) { store.deleteFitness(result.id) }
                        }
                    }
            }
        } header: { Text("Results") }
        footer: { Text("Tap a result for details.") }
    }
    private func resultRow(_ result: FitnessResult) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            AdaptiveRow {
                HStack {
                    Text(String(format: "%.0f", result.vo2max)).font(.title3.bold())
                    Text("mL/kg/min").font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Text(result.date, style: .date).font(.caption).foregroundStyle(.secondary)
            }
            Text(result.source).font(.caption).foregroundStyle(.secondary)
            if let test = result.fieldTest {
                Label("\(test.timeLabel) · view test inputs", systemImage: test.kind.symbol).font(RunType.caption).foregroundStyle(RunStyle.accentText)
            }
        }.padding(.vertical, 5)
    }
    @ViewBuilder private func sheetContent(_ destination: FitnessSheet) -> some View {
        switch destination {
        case .external: FitnessEntryView()
        case .profile: ProfileEditor(startFresh: store.state.isDemo)
        }
    }
}

private struct FitnessResultDetailView: View {
    @Environment(\.dismiss) private var dismiss
    let result: FitnessResult
    var body: some View {
        Group {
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
                Section { Text("Compare results from the same test.").font(.footnote).foregroundStyle(.secondary) }
            }
            .navigationTitle("Fitness result").navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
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
    @State private var validationAttempt = 0

    var body: some View {
        NavigationStack {
            Form {
                Section("An existing result") {
                    TextField("VO₂max · mL/kg/min", text: $value).keyboardType(.numberPad)
                        .accessibilityLabel("VO₂max")
                        .formFieldError(validation?.hasPrefix("Enter a whole") == true ? validation : nil, value: value)
                    Picker("Result source", selection: $source.selectionFeedback()) {
                        Text("Laboratory test").tag("Laboratory test")
                        Text("Other field test").tag("Field-test estimate")
                        Text("Wearable estimate").tag("Wearable estimate")
                    }
                    if source == "Field-test estimate" {
                        TextField("Test name / protocol", text: $methodName)
                            .accessibilityLabel("Test name")
                            .formFieldError(methodName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && validation == "Enter the test name." ? validation : nil, value: methodName)
                    }
                    DatePicker("Test date", selection: $date.selectionFeedback(), in: ...Date(), displayedComponents: .date)
                }
                Section {
                    Text("Only enter a VO₂max number you already have.")
                }.font(.footnote).foregroundStyle(.secondary)
                if store.state.isDemo {
                    Section { Text("Sample data. Choose Make it yours on Today to start fresh.").font(.footnote) }
                }
                if let validation { Section { FormErrorMessage(message: validation, attempt: validationAttempt, font: .body) } }
            }
            .scrollToFormError(attempt: validationAttempt)
            .navigationTitle("Add existing result").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { AppBackButton() }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).bold() }
            }
        }
    }
    private func save() {
        validation = nil
        defer { if validation != nil { validationAttempt += 1 } }
        guard let number = Double(value), number.isFinite, number.rounded() == number, (10...90).contains(number) else {
            validation = "Enter a whole VO₂max result between 10 and 90 mL/kg/min."; return
        }
        let name = methodName.trimmingCharacters(in: .whitespacesAndNewlines)
        if source == "Field-test estimate", name.isEmpty {
            validation = "Enter the test name."; return
        }
        let result = FitnessResult(date: date, vo2max: number, source: source == "Field-test estimate" ? "External field test · \(name)" : source)
        if store.saveFitness(result) {
            dismiss()
        } else { validation = store.errorMessage ?? "Your result could not be saved. Please try again." }
    }
}
