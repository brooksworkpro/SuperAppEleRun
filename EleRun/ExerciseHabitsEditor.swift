import SwiftUI

struct ExerciseHabitsEditor: View {
    @Binding var habits: ExerciseHabits

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Your usual exercise").font(.headline)
            Text("Use your usual exercise habits, not your planned routine.")
                .font(.subheadline).foregroundStyle(.secondary)
            frequency
            if let choice = habits.frequency, choice != .lessThanWeekly {
                intensity
                duration
            }
            Text("Current habits, not exercise goals.")
                .font(.caption).foregroundStyle(.secondary)
        }.runCard()
    }
    private var frequency: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("How often do you exercise?").font(.subheadline.weight(.medium))
            Picker("How often", selection: $habits.frequency.selectionFeedback()) {
                Text("Choose an answer").tag(nil as ExerciseFrequency?)
                ForEach(ExerciseFrequency.allCases) { value in Text(value.title).tag(Optional(value)) }
            }.labelsHidden().pickerStyle(.menu)
                .accessibilityIdentifier("profile.exerciseFrequency")
        }
    }
    private var intensity: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("How hard do you usually exercise?").font(.subheadline.weight(.medium))
            Picker("Usual effort", selection: $habits.intensity.selectionFeedback()) {
                Text("Choose an answer").tag(nil as ExerciseIntensity?)
                ForEach(ExerciseIntensity.allCases) { value in Text(value.title).tag(Optional(value)) }
            }.labelsHidden().pickerStyle(.menu)
                .accessibilityIdentifier("profile.exerciseIntensity")
        }
    }
    private var duration: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("How long is a usual session?").font(.subheadline.weight(.medium))
            Picker("Usual session length", selection: $habits.duration.selectionFeedback()) {
                Text("Choose an answer").tag(nil as ExerciseDuration?)
                ForEach(ExerciseDuration.allCases) { value in Text(value.title).tag(Optional(value)) }
            }.labelsHidden().pickerStyle(.menu)
                .accessibilityIdentifier("profile.exerciseDuration")
        }
    }
}

struct ProfileEstimatePreview: View {
    let profile: RunnerProfile
    private var vo2: Double? { ProfileFitnessEstimate.vo2peak(profile) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Automatic fitness estimate", systemImage: "gauge.with.dots.needle.67percent").font(.headline)
            if let vo2 {
                LabeledContent("Aerobic fitness", value: String(format: "%.0f mL/kg/min", vo2))
                LabeledContent("Estimated cardio age", value: FitnessScience.ageLabel(FitnessScience.cardioAge(vo2max: vo2, sex: profile.referenceSex)))
                Text("Estimated VO₂peak from your profile. Not a measured result.")
                    .font(.caption).foregroundStyle(.secondary)
                Text("Study error: about 5–6 mL/kg/min; individual error may be larger.")
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                Text(ProfileFitnessEstimate.unavailableReason(profile)).font(.subheadline).foregroundStyle(.secondary)
            }
            Text("Entered results and selected Health readings take priority.")
                .font(.caption).foregroundStyle(.secondary)
            Link("HUNT study · Nes and colleagues, 2011", destination: ResearchSources.huntEstimate).font(.caption)
        }.runCard()
    }
}
