import SwiftUI

struct FieldTestReviewView: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var pulseValue = ""
    @State private var pulseSample: HealthReading?
    /// iOS 26+: the live reading closest to the finish, preferred over the Health lookup.
    @State private var liveSample: LiveHeartRate.FinishReading?
    @State private var pulseEdited = false
    @State private var queryingPulse = false
    @State private var pulseNote: String?
    @State private var previousAge: Double?
    @State private var previousWasProfile = false
    @State private var validation: String?
    @State private var validationAttempt = 0
    @State private var appliedResult: FitnessResult?
    @State private var resultID = UUID()
    @FocusState private var pulseFocused: Bool
    let kind: FieldTestKind
    let runtime: FieldTestRuntime
    let profile: RunnerProfile
    @Binding var resultApplied: Bool

    var body: some View {
        Group {
            if let appliedResult {
                CardioAgeReveal(result: appliedResult, previousAge: previousAge,
                    previousWasProfile: previousWasProfile, referenceSex: profile.referenceSex)
            } else {
                Form {
                    finishHeader.emberSection()
                    if kind.usesPulseInEquation { pulseSection.emberSection() }
                    submitSection.emberSection()
                }.emberList().scrollToFormError(attempt: validationAttempt)
            }
        }
        .tint(RunStyle.accentText)
        .task(id: scenePhase) {
            if scenePhase == .active { await loadPulse() }
        }
        .onChange(of: pulseValue) { _, _ in validation = nil }
        .onChange(of: runtime.finishReading) { _, _ in _ = useLiveReading() }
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
            LabeledContent("Recorded distance", value: store.preferences.units.completedDistance(runtime.gpsMeters / 1000))
            if runtime.lowerConfidence {
                Label("Lower confidence · GPS gaps", systemImage: "location.slash").font(.subheadline)
                    .foregroundStyle(RunStyle.secondaryText)
            }
            if runtime.finalizingDistance {
                ProgressView("Finishing GPS measurement…").font(.subheadline)
            }
            if let issue = runtime.measurementIssue { Text(issue).font(.footnote).foregroundStyle(.red) }
        }
    }
    private var pulseSection: some View {
        Section {
            HStack {
                TextField("Heart rate", text: Binding(get: { pulseValue }, set: {
                    pulseEdited = true
                    pulseValue = $0
                }))
                    .keyboardType(.numberPad).focused($pulseFocused)
                    .accessibilityLabel("Heart rate at the finish, in beats per minute")
                    .accessibilityIdentifier("fitnessTest.pulse")
                    .formFieldError(validation?.hasPrefix("Enter your heart") == true ? validation : nil, value: pulseValue)
                    .onSubmit(applyResult)
                Text("bpm").foregroundStyle(.secondary)
            }.alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
            if let liveSample {
                Text("\(liveSample.sourceTitle)\(pulseEdited ? " suggestion" : "") · \(liveSample.reading.date.formatted(date: .omitted, time: .standard))")
                    .font(.caption).foregroundStyle(.secondary)
            } else if let pulseSample {
                Text("Health\(pulseEdited ? " suggestion" : "") · \(pulseSample.source) · \(pulseSample.date.formatted(date: .omitted, time: .standard))")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if queryingPulse { ProgressView("Looking for a finish sample…").font(.caption) }
            if let pulseNote { Text(pulseNote).font(.caption).foregroundStyle(.secondary) }
            if store.preferences.healthRequested != false {
                Button("Refresh finish heart rate") { Task { await loadPulse() } }
            } else {
                Text("Health sharing is off; enter your finish heart rate.").font(.caption).foregroundStyle(.secondary)
            }
        } header: {
            Text("Finish heart rate")
        } footer: {
            Text("Review the sample within 60 seconds of the finish, or enter your measured heart rate.")
        }
    }
    private var submitSection: some View {
        Section {
            Button("Show result", action: applyResult).buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("fitnessTest.calculate")
                .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
            if let validation { FormErrorMessage(message: validation, attempt: validationAttempt, font: .footnote) }
        }
    }
    /// Prefills the live reading closest to the finish (within 15 seconds); still editable.
    private func useLiveReading() -> Bool {
        guard kind.usesPulseInEquation, !resultApplied, let reading = runtime.finishReading else { return false }
        liveSample = reading
        pulseSample = nil
        pulseNote = nil
        if !pulseEdited { pulseValue = String(Int(reading.reading.bpm.rounded())) }
        return true
    }
    private func loadPulse() async {
        if useLiveReading() { return }
        guard kind.usesPulseInEquation, !resultApplied, !queryingPulse,
              store.preferences.healthRequested != false, let finish = runtime.finishedAt else { return }
        queryingPulse = true
        pulseNote = nil
        defer { queryingPulse = false }
        let sample = await store.health.finishHeartRate(near: finish)
        guard !Task.isCancelled, !resultApplied, liveSample == nil else { return }
        guard let sample else {
            pulseNote = "No shared sample within 60 seconds; enter your finish heart rate."
            return
        }
        pulseSample = sample
        if !pulseEdited { pulseValue = String(Int(sample.value.rounded())) }
    }
    private func applyResult() {
        guard !resultApplied, appliedResult == nil else { return }
        pulseFocused = false
        validation = nil
        defer { if validation != nil { validationAttempt += 1 } }
        guard runtime.phase == .finished, !runtime.finalizingDistance else {
            validation = "Finishing GPS measurement…"
            return
        }
        if let issue = runtime.measurementIssue { validation = issue; return }
        let pulse = Int(pulseValue.trimmingCharacters(in: .whitespacesAndNewlines))
        if kind.usesPulseInEquation, pulse.map({ (40...220).contains($0) }) != true {
            validation = "Enter your heart rate at the finish (40–220 bpm)."
            return
        }
        let usesLivePulse = !pulseEdited && liveSample != nil
        let usesHealthPulse = !pulseEdited && !usesLivePulse && pulseSample != nil
        let pulseMethod = usesLivePulse ? "\(liveSample?.sourceTitle ?? "Live heart rate") · during the test"
            : usesHealthPulse ? "Apple Health · \(pulseSample?.source ?? "")" : "Self-measured · bpm"
        let performance = FieldTestPerformance(kind: kind, version: 3, age: profile.age,
            maleStudyGroup: profile.referenceSex == .male, weightKG: profile.weightKG,
            elapsedSeconds: runtime.elapsed, measuredMeters: runtime.gpsMeters,
            finishPulse: kind.usesPulseInEquation ? pulse : nil,
            pulseMethod: kind.usesPulseInEquation ? pulseMethod : nil, gpsMeters: runtime.gpsMeters,
            lowerConfidence: runtime.lowerConfidence, gpsGapSeconds: runtime.gpsGapSeconds,
            pedometerMeters: runtime.pedometerMeters,
            finishPulseDate: usesLivePulse ? liveSample?.reading.date : usesHealthPulse ? pulseSample?.date : nil)
        if let issue = performance.validationIssue(units: store.preferences.units) { validation = issue; return }
        guard let estimate = performance.estimate else { return }
        let result = FitnessResult(id: resultID, date: runtime.finishedAt ?? .now, vo2max: estimate,
            source: performance.sourceKey, fieldTest: performance)
        let oldAge = store.cardioAge
        let oldWasProfile = store.isProfileEstimate
        guard store.saveFitness(result) else {
            validation = store.errorMessage ?? "Your result could not be saved. Try again."
            return
        }
        previousAge = oldAge
        previousWasProfile = oldWasProfile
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
            LabeledContent(performance.usesGPS ? "Recorded distance" : "Measured course distance",
                value: store.preferences.units.completedDistance(performance.measuredMeters / 1000))
            if let pulse = performance.finishPulse {
                LabeledContent("Finish heart rate", value: "\(pulse) bpm")
                Text(performance.pulseMethod ?? "Finish pulse").font(.caption)
            }
            if performance.lowerConfidence == true {
                Label("Lower confidence · GPS gaps", systemImage: "location.slash")
                if let seconds = performance.gpsGapSeconds {
                    LabeledContent("GPS gap time", value: "\(Int(seconds.rounded())) sec")
                }
                if let meters = performance.pedometerMeters, meters > 0 {
                    LabeledContent("Motion-assisted distance", value: store.preferences.units.completedDistance(meters / 1000))
                }
            }
            LabeledContent("Study group", value: performance.maleStudyGroup ? "Male" : "Female")
            if performance.kind.usesPulseInEquation {
                LabeledContent("Weight at test", value: store.preferences.units.weight(performance.weightKG))
            }
            Text("Published equation; measurements are converted automatically.")
            if performance.usesGPS {
                Text((performance.pedometerMeters ?? 0) > 0
                     ? "GPS and motion-assisted distance with continuous timing in EleRun."
                     : "GPS distance and continuous time recorded in EleRun.")
            } else {
                Text("Timed in EleRun. Course and protocol confirmed by you.")
            }
            if performance.kind == .cooper, performance.finishPulse != nil {
                Text("The Cooper equation uses distance, not heart rate.")
            }
            Link(destination: performance.kind.researchURL) { Text("Original study").minimumTapTarget() }
            if performance.kind != .cooper {
                Link(destination: ResearchSources.fieldTestGuide) { Text("Equation · University of Houston").minimumTapTarget() }
            }
        }.font(.caption).foregroundStyle(.secondary).padding(.vertical, 10)
    }
}
