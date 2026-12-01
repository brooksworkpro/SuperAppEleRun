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
                Text("If you feel well, cool down with easy walking. This is a field-test estimate, not measured oxygen use or a diagnosis. Compare repeat attempts using the same protocol and similar conditions.")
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
                Text("Use a monitor reading taken at the finish, or count your pulse for the first 10 seconds after finishing. Enter the number you counted below. If you missed the finish reading, do not use a later resting pulse.")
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
            Picker("How was it measured?", selection: $pulseMode) {
                Text("10-second count").tag("10-second count")
                Text("Monitor · bpm").tag("Monitor · bpm")
            }
            TextField(pulseMode == "10-second count" ? "Beats counted in 10 seconds" : "Heart rate in bpm", text: $pulseValue)
                .keyboardType(.numberPad).accessibilityIdentifier("fitnessTest.pulse")
            if let pulse { LabeledContent("Finish pulse", value: "\(pulse) bpm") }
            Toggle("I measured this immediately at the finish, not after recovery", isOn: $immediatePulse)
            Text("A 10-second count is multiplied by 6. EleRun does not read your pulse from the iPhone or substitute a saved Health or resting-heart-rate reading.")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }
    private var distanceSection: some View {
        Section("Measured distance at 12:00") {
            TextField("Distance · \(store.preferences.units == .imperial ? "mi" : "km")", text: $measuredDistance)
                .keyboardType(.decimalPad).accessibilityIdentifier("fitnessTest.distance")
            Text("Use course markings or your helper’s lap count, including the final partial lap. Each standard track lap is \(store.preferences.units.courseDistance(0.4)); multiply by completed laps and add the partial lap in the same units. Four laps are \(store.preferences.units.courseDistance(1.6)), not exactly one mile. Use the marked distance without rounding each lap first.")
                .font(.footnote).foregroundStyle(.secondary)
            if runtime.usesGPS {
                LabeledContent("GPS reference only", value: store.preferences.units.distance(runtime.gpsMeters / 1000))
            }
        }
    }
    private func estimateSection(_ performance: FieldTestPerformance, estimate: Double) -> some View {
        Section("Your field-test estimate") {
            VStack(alignment: .leading, spacing: 6) {
                Text(String(format: "%.1f", estimate)).font(.system(size: 46, weight: .semibold, design: .rounded)).foregroundStyle(RunStyle.orange)
                Text("estimated VO₂max · mL/kg/min").font(.subheadline)
                Text("Cardio-age comparison: \(FitnessScience.ageLabel(FitnessScience.cardioAge(vo2max: estimate, sex: profile.referenceSex))) years")
                    .font(.subheadline).foregroundStyle(.secondary)
            }.padding(.vertical, 8)
            Text("Saving uses this result in place of the profile estimate. It does not prove that your fitness improved or that this estimate is closer to your true VO₂max.")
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
            guard let distance = Double(measuredDistance.replacingOccurrences(of: ",", with: ".")), distance.isFinite else { return nil }
            meters = distance * (store.preferences.units == .imperial ? 1609.344 : 1000)
        } else { meters = 1609.344 }
        return FieldTestPerformance(kind: kind, age: profile.age, maleStudyGroup: profile.referenceSex == .male,
            weightKG: profile.weightKG, elapsedSeconds: runtime.elapsed, measuredMeters: meters,
            finishPulse: kind.needsPulse ? pulse : nil, pulseMethod: kind.needsPulse ? pulseMode : nil,
            gpsMeters: runtime.usesGPS ? runtime.gpsMeters : nil)
    }
    private func calculate() {
        guard followedProtocol, !kind.needsPulse || immediatePulse else {
            validation = "Confirm that you followed the full protocol\(kind.needsPulse ? " and measured pulse immediately at the finish" : ""). Otherwise this attempt cannot give an estimate."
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
            LabeledContent("Measured course distance", value: store.preferences.units.distance(performance.measuredMeters / 1000))
            if let pulse = performance.finishPulse {
                LabeledContent("Finish pulse", value: "\(pulse) bpm")
                Text(performance.pulseMethod ?? "Finish pulse").font(.caption)
            }
            LabeledContent("Age at test", value: "\(performance.age)")
            LabeledContent("Study group", value: performance.maleStudyGroup ? "Male" : "Female")
            if performance.kind.needsPulse { LabeledContent("Weight at test", value: store.preferences.units.weight(performance.weightKG)) }
            Text("Study equation in its published units; EleRun converts your saved measurements automatically.")
            Text(performance.kind.equation)
            Text("The timer was run in EleRun; the measured course and protocol were confirmed by the user. GPS did not determine the calculation. Raw inputs are retained with this result.")
            Link("Original study", destination: performance.kind.researchURL)
            if performance.kind != .cooper { Link("Equation and practical instructions · University of Houston", destination: ResearchSources.fieldTestGuide) }
        }.font(.caption).foregroundStyle(.secondary).padding(.vertical, 10)
    }
}
