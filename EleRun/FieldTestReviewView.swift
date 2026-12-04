import SwiftUI

struct FieldTestReviewView: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var pulseValue = ""
    @State private var pulseMode = "10-second count"
    @State private var measuredDistance = ""
    @State private var followedProtocol = false
    @State private var immediatePulse = false
    @State private var showEstimate = false
    @State private var validation: String?
    @State private var milestone: FitnessMilestone?
    @State private var saved = false
    @State private var resultID = UUID()
    let kind: FieldTestKind
    let runtime: FieldTestRuntime
    let profile: RunnerProfile

    var body: some View {
        Form {
            finishHeader
            if kind.needsPulse { pulseSection } else { distanceSection }
            Section("Confirm the attempt") {
                Toggle(kind == .cooper ? "I completed all 12 minutes and recorded distance at the finish signal on a flat measured course" : "I completed \(kind.courseDistance(units: store.preferences.units)), without breaks or mixing walking and jogging", isOn: $followedProtocol)
                Text("Do not save if symptoms, a stop, traffic, hills, an unmeasured route, or an interruption changed the test. GPS alone cannot verify the distance.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section {
                Button("Calculate my estimate", action: calculate).font(.headline).foregroundStyle(RunStyle.orange)
                    .accessibilityIdentifier("fitnessTest.calculate")
                if let validation { Text(validation).foregroundStyle(.red).font(.footnote) }
            }
            if showEstimate, let performance, let estimate = performance.estimate {
                estimateSection(performance, estimate: estimate)
            }
            Section {
                Text("Cool down walking if you feel well. Compare the same test in similar conditions.")
                    .font(.footnote).foregroundStyle(.secondary)
                Link("Study and method", destination: kind.researchURL)
            }
        }
        .tint(RunStyle.orange)
        .onChange(of: pulseValue) { _, _ in clearCalculation() }
        .onChange(of: pulseMode) { _, _ in clearCalculation() }
        .onChange(of: measuredDistance) { _, _ in clearCalculation() }
        .onChange(of: followedProtocol) { _, _ in clearCalculation() }
        .onChange(of: immediatePulse) { _, _ in clearCalculation() }
        .sheet(item: $milestone, onDismiss: { dismiss() }) { FitnessMilestoneView(milestone: $0) }
    }
    private var finishHeader: some View {
        Section {
            Label("Test complete — review before saving", systemImage: "checkmark.circle").font(.headline)
            LabeledContent("Timed in EleRun", value: FieldTestPerformance(kind: kind, age: profile.age,
                maleStudyGroup: profile.referenceSex == .male, weightKG: profile.weightKG,
                elapsedSeconds: runtime.elapsed, measuredMeters: 1609.344).timeLabel)
            if kind.needsPulse {
                Text("Measure your finish pulse now").font(.title3.bold()).foregroundStyle(RunStyle.orange)
                pulseWindow
                Text("Use a finish monitor reading or an immediate 10-second count. If missed, don’t enter a later pulse.")
                    .font(.subheadline)
            } else {
                Text("Enter the distance marked at 12:00, not the distance you reached during your cool-down.").font(.subheadline)
            }
        }
    }
    private var pulseWindow: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { context in
            let passed = context.date.timeIntervalSince(runtime.finishedAt ?? context.date)
            let remaining = max(0, Int(ceil(10 - passed)))
            Text(remaining > 0 ? "10-second pulse count: \(remaining)s remaining" : "10-second count window ended. Enter only a pulse reading taken at the finish.")
                .font(.callout.monospacedDigit()).foregroundStyle(.secondary)
        }
    }
    private var pulseSection: some View {
        Section("Pulse recorded immediately at the finish") {
            Picker("How was it measured?", selection: $pulseMode.selectionFeedback()) {
                Text("10-second count").tag("10-second count")
                Text("Monitor · bpm").tag("Monitor · bpm")
            }
            TextField(pulseMode == "10-second count" ? "Beats counted in 10 seconds" : "Heart rate in bpm", text: $pulseValue)
                .keyboardType(.numberPad).accessibilityIdentifier("fitnessTest.pulse")
            if let pulse { LabeledContent("Finish pulse", value: "\(pulse) bpm") }
            Toggle("I measured this immediately at the finish, not after recovery", isOn: $immediatePulse)
            Text("10-second count × 6 = bpm. Enter your measured pulse; Health readings aren’t used.")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }
    private var distanceSection: some View {
        Section("Measured distance at 12:00") {
            TextField("Distance · \(store.preferences.units == .imperial ? "ft" : "m")", text: $measuredDistance)
                .keyboardType(.numberPad).accessibilityIdentifier("fitnessTest.distance")
            Text("Record total marked distance in \(store.preferences.units == .imperial ? "feet" : "meters") at 12:00, including partial laps. Use unrounded distances; four 400 m laps aren’t a mile.")
                .font(.footnote).foregroundStyle(.secondary)
            if runtime.usesGPS {
                LabeledContent("GPS reference only", value: store.preferences.units.distance(runtime.gpsMeters / 1000))
            }
        }
    }
    private func estimateSection(_ performance: FieldTestPerformance, estimate: Double) -> some View {
        Section("Your field-test estimate") {
            VStack(alignment: .leading, spacing: 6) {
                Text(String(format: "%.0f", estimate)).font(.system(size: 46, weight: .semibold, design: .rounded)).foregroundStyle(RunStyle.orange)
                Text("estimated VO₂max · mL/kg/min").font(.subheadline)
                Text("Cardio-age comparison: \(FitnessScience.ageLabel(FitnessScience.cardioAge(vo2max: estimate, sex: profile.referenceSex))) years")
                    .font(.subheadline).foregroundStyle(.secondary)
            }.padding(.vertical, 8)
            Text("Saving replaces your profile estimate. It’s still an estimate.")
                .font(.footnote).foregroundStyle(.secondary)
            Button(saved ? "Result saved" : "Save & use estimate") { save(performance, estimate: estimate) }
                .font(.headline).foregroundStyle(RunStyle.orange).disabled(saved)
            DisclosureGroup("Calculation and inputs") { FieldTestEvidenceView(performance: performance) }
        }
    }
    private var pulse: Int? {
        guard let number = Int(pulseValue.trimmingCharacters(in: .whitespaces)), (1...220).contains(number) else { return nil }
        return pulseMode == "10-second count" ? number * 6 : number
    }
    private var performance: FieldTestPerformance? {
        let meters: Double
        if kind == .cooper {
            guard let distance = Double(measuredDistance), distance.isFinite, distance.rounded() == distance else { return nil }
            meters = distance * (store.preferences.units == .imperial ? 0.3048 : 1)
        } else { meters = 1609.344 }
        return FieldTestPerformance(kind: kind, age: profile.age, maleStudyGroup: profile.referenceSex == .male,
            weightKG: profile.weightKG, elapsedSeconds: runtime.elapsed, measuredMeters: meters,
            finishPulse: kind.needsPulse ? pulse : nil, pulseMethod: kind.needsPulse ? pulseMode : nil,
            gpsMeters: runtime.usesGPS ? runtime.gpsMeters : nil)
    }
    private func calculate() {
        guard followedProtocol, !kind.needsPulse || immediatePulse else {
            validation = "Enter a result only if you followed the full protocol\(kind.needsPulse ? " and measured pulse immediately at the finish" : "")."
            return
        }
        guard let performance else { validation = "Enter the measured distance at 12:00."; return }
        if let issue = performance.validationIssue(units: store.preferences.units) { validation = issue; showEstimate = false; return }
        validation = nil
        showEstimate = true
    }
    private func clearCalculation() { showEstimate = false; validation = nil }
    private func save(_ performance: FieldTestPerformance, estimate: Double) {
        guard !saved, followedProtocol, !kind.needsPulse || immediatePulse, performance.validationIssue == nil else { return }
        let result = FitnessResult(id: resultID, date: runtime.finishedAt ?? .now, vo2max: estimate,
            source: kind.sourceKey, fieldTest: performance)
        if store.saveFitness(result) {
            saved = true
            if let pending = store.state.fitnessJourney?.pending, pending.id == result.id { milestone = pending }
            else { dismiss() }
        } else { validation = store.errorMessage ?? "Your result could not be saved. Try again." }
    }
}

struct FieldTestEvidenceView: View {
    @Environment(EleRunStore.self) private var store
    let performance: FieldTestPerformance
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            LabeledContent("Method", value: performance.kind.method)
            LabeledContent("Time", value: performance.timeLabel)
            LabeledContent("Measured course distance", value: performance.kind.needsPulse ? "1 mile · 1,760 yd" : store.preferences.units.courseDistance(performance.measuredMeters / 1000))
            if let pulse = performance.finishPulse {
                LabeledContent("Finish pulse", value: "\(pulse) bpm")
                Text(performance.pulseMethod ?? "Finish pulse").font(.caption)
            }
            LabeledContent("Age at test", value: "\(performance.age)")
            LabeledContent("Study group", value: performance.maleStudyGroup ? "Male" : "Female")
            if performance.kind.needsPulse { LabeledContent("Weight at test", value: store.preferences.units.weight(performance.weightKG)) }
            Text("Published equation; measurements are converted automatically.")
            Text(performance.kind.equation)
            Text("Timed in EleRun. Course and protocol confirmed by you. GPS isn’t used in the calculation.")
            Link("Original study", destination: performance.kind.researchURL)
            if performance.kind != .cooper { Link("Equation and practical instructions · University of Houston", destination: ResearchSources.fieldTestGuide) }
        }.font(.caption).foregroundStyle(.secondary).padding(.vertical, 10)
    }
}
