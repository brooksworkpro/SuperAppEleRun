import SwiftUI

struct ExerciseHabitsEditor: View {
    @Binding var habits: ExerciseHabits

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Your usual exercise").font(.headline)
            frequency
            if let choice = habits.frequency, choice != .lessThanWeekly {
                intensity
                duration
            }
        }.runCard()
    }
    private var frequency: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("How often do you exercise?").font(.subheadline.weight(.medium))
            Picker("How often", selection: $habits.frequency.selectionFeedback()) {
                Text("Choose an answer").tag(nil as ExerciseFrequency?)
                ForEach(ExerciseFrequency.allCases) { value in Text(value.title).tag(Optional(value)) }
            }.labelsHidden().pickerStyle(.menu).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("profile.exerciseFrequency")
        }
    }
    private var intensity: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("How hard do you usually exercise?").font(.subheadline.weight(.medium))
            Picker("Usual effort", selection: $habits.intensity.selectionFeedback()) {
                Text("Choose an answer").tag(nil as ExerciseIntensity?)
                ForEach(ExerciseIntensity.allCases) { value in Text(value.title).tag(Optional(value)) }
            }.labelsHidden().pickerStyle(.menu).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("profile.exerciseIntensity")
        }
    }
    private var duration: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("How long is a usual session?").font(.subheadline.weight(.medium))
            Picker("Usual session length", selection: $habits.duration.selectionFeedback()) {
                Text("Choose an answer").tag(nil as ExerciseDuration?)
                ForEach(ExerciseDuration.allCases) { value in Text(value.title).tag(Optional(value)) }
            }.labelsHidden().pickerStyle(.menu).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("profile.exerciseDuration")
        }
    }
}

struct ProfileEstimatePreview: View {
    let profile: RunnerProfile
    var unansweredExerciseMessage: String? = nil
    private var vo2: Double? { ProfileFitnessEstimate.vo2peak(profile) }
    private var unavailableReason: String {
        if profile.exerciseHabits?.index == nil, let unansweredExerciseMessage {
            return unansweredExerciseMessage
        }
        return ProfileFitnessEstimate.unavailableReason(profile)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Automatic fitness estimate", systemImage: "gauge.with.dots.needle.67percent").font(.headline)
            if let vo2 {
                LabeledContent("Aerobic fitness") {
                    NumberWithUnit(value: String(format: "%.0f", vo2), unit: "mL/kg/min")
                }
                LabeledContent("Estimated cardio age", value: FitnessScience.ageLabel(FitnessScience.cardioAge(vo2max: vo2, sex: profile.referenceSex)))
            } else {
                Text(unavailableReason).font(.subheadline).foregroundStyle(.secondary)
            }
        }.labeledContentStyle(AdaptiveLabeledStyle()).runCard()
    }
}
