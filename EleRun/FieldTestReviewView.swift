import SwiftUI

struct FieldTestReviewView: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var pulseValue = ""
    @State private var validation: String?
    @State private var appliedResult: FitnessResult?
    @State private var resultID = UUID()
    @FocusState private var pulseFocused: Bool
    let kind: FieldTestKind
    let runtime: FieldTestRuntime
    let profile: RunnerProfile
    @Binding var resultApplied: Bool

    var body: some View {
        Form {
            if let appliedResult {
                resultSection(appliedResult)
            } else {
                finishHeader
                pulseSection
                submitSection
            }
        }
        .tint(RunStyle.orange)
        .onChange(of: pulseValue) { _, _ in validation = nil }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Show result", action: applyResult)
            }
        }
    }
    private var finishHeader: some View {
        Section {
            Label("Test complete", systemImage: "checkmark.circle").font(.headline)
            LabeledContent("Time", value: runtime.elapsedLabel)
            LabeledContent("GPS distance", value: store.preferences.units.completedDistance(runtime.gpsMeters / 1000))
            if runtime.finalizingDistance {
                ProgressView("Finishing GPS measurement…").font(.subheadline)
            }
            if let issue = runtime.measurementIssue { Text(issue).font(.footnote).foregroundStyle(.red) }
        }
    }
    private var pulseSection: some View {
        Section {
            HStack {
                TextField("Heart rate", text: $pulseValue)
                    .keyboardType(.numberPad).focused($pulseFocused)
                    .accessibilityLabel("Heart rate at the finish, in beats per minute")
                    .accessibilityIdentifier("fitnessTest.pulse")
                    .onSubmit(applyResult)
                Text("bpm").foregroundStyle(.secondary)
            }
        } header: {
            Text("Finish heart rate")
        } footer: {
            Text("Enter your heart rate measured at the finish.")
        }
    }
    private var submitSection: some View {
        Section {
            Button("Show result", action: applyResult).font(.headline).foregroundStyle(RunStyle.orange)
                .accessibilityIdentifier("fitnessTest.calculate")
            if let validation { Text(validation).font(.footnote).foregroundStyle(.red) }
        }
    }
    private func resultSection(_ result: FitnessResult) -> some View {
        Section {
            Label("Result applied", systemImage: "checkmark.circle.fill")
                .font(.headline).foregroundStyle(RunStyle.orange)
                .accessibilityIdentifier("fitnessTest.applied")
            Text(String(format: "%.0f", result.vo2max))
                .font(.system(size: 56, weight: .semibold, design: .rounded))
            Text("Estimated VO₂max · mL/kg/min").font(.subheadline).foregroundStyle(.secondary)
            Text("Your fitness baseline is updated.").font(.subheadline)
            if let performance = result.fieldTest {
                LabeledContent("Time", value: performance.timeLabel)
                LabeledContent("GPS distance", value: store.preferences.units.completedDistance(performance.measuredMeters / 1000))
                if let pulse = performance.finishPulse {
                    LabeledContent("Finish heart rate", value: "\(pulse) bpm")
                }
            }
            Button("Done") { dismiss() }.font(.headline).foregroundStyle(RunStyle.orange)
        }
    }
    private func applyResult() {
        guard !resultApplied, appliedResult == nil else { return }
        guard runtime.phase == .finished, !runtime.finalizingDistance else {
            validation = "Finishing GPS measurement…"
            return
        }
        if let issue = runtime.measurementIssue { validation = issue; return }
        guard let pulse = Int(pulseValue.trimmingCharacters(in: .whitespacesAndNewlines)),
              (40...220).contains(pulse) else {
            validation = "Enter your heart rate at the finish (40–220 bpm)."
            return
        }
        let performance = FieldTestPerformance(kind: kind, version: 2, age: profile.age,
            maleStudyGroup: profile.referenceSex == .male, weightKG: profile.weightKG,
            elapsedSeconds: runtime.elapsed, measuredMeters: runtime.gpsMeters,
            finishPulse: pulse, pulseMethod: "Self-measured · bpm", gpsMeters: runtime.gpsMeters)
        if let issue = performance.validationIssue(units: store.preferences.units) { validation = issue; return }
        guard let estimate = performance.estimate else { return }
        let result = FitnessResult(id: resultID, date: runtime.finishedAt ?? .now, vo2max: estimate,
            source: performance.sourceKey, fieldTest: performance)
        guard store.saveFitness(result) else {
            validation = store.errorMessage ?? "Your result could not be saved. Try again."
            return
        }
        pulseFocused = false
        validation = nil
        appliedResult = result
        resultApplied = true
    }
}

struct FieldTestEvidenceView: View {
    @Environment(EleRunStore.self) private var store
    let performance: FieldTestPerformance
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            LabeledContent("Method", value: performance.kind.method)
            LabeledContent("Time", value: performance.timeLabel)
            LabeledContent(performance.usesGPS ? "GPS distance" : "Measured course distance",
                value: store.preferences.units.completedDistance(performance.measuredMeters / 1000))
            if let pulse = performance.finishPulse {
                LabeledContent("Finish heart rate", value: "\(pulse) bpm")
                Text(performance.pulseMethod ?? "Finish pulse").font(.caption)
            }
            LabeledContent("Study group", value: performance.maleStudyGroup ? "Male" : "Female")
            if performance.kind.usesPulseInEquation {
                LabeledContent("Weight at test", value: store.preferences.units.weight(performance.weightKG))
            }
            Text("Published equation; measurements are converted automatically.")
            Text(performance.usesGPS ? "GPS distance and continuous time recorded in EleRun." : "Timed in EleRun. Course and protocol confirmed by you.")
            if performance.kind == .cooper, performance.finishPulse != nil {
                Text("The Cooper equation uses distance, not heart rate.")
            }
            Link("Original study", destination: performance.kind.researchURL)
            if performance.kind != .cooper {
                Link("Equation · University of Houston", destination: ResearchSources.fieldTestGuide)
            }
        }.font(.caption).foregroundStyle(.secondary).padding(.vertical, 10)
    }
}
