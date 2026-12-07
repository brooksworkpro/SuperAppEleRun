import SwiftUI

struct FirstRunActivity: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Bindable var draft: FirstRunDraft
    let error: String?
    let errorAttempt: Int
    let back: () -> Void
    let save: () -> Void
    @AccessibilityFocusState private var errorFocused: Bool
    var body: some View {
        FirstRunPage {
            VStack(alignment: .leading, spacing: 24) {
                FirstRunTopBar(step: 4, back: back)
                FirstRunHeading(title: "How you move now", subtitle: "Be honest. Your plan starts where you are.")
                frequency
                if draft.habits.frequency != nil && draft.habits.frequency != .lessThanWeekly {
                    intensity
                    duration
                }
                if let error { Text(error).font(.callout).foregroundStyle(.red).accessibilityFocused($errorFocused) }
            }
        } actions: {
            PrimaryButton(title: "See my cardio age", action: save).disabled(draft.habits.index == nil)
        }
        .onChange(of: errorAttempt) { _, _ in errorFocused = true }
    }
    private func columns(_ count: Int) -> [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 10), count: typeSize.isAccessibilitySize ? 1 : count)
    }
    private var frequency: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("How often do you exercise?").font(.headline)
            LazyVGrid(columns: columns(2), spacing: 10) {
                ForEach(ExerciseFrequency.allCases) { option in
                    FirstRunPill(title: frequencyTitle(option), caption: option == .lessThanWeekly ? "Less than once a week" : nil,
                                 selected: draft.habits.frequency == option) { draft.habits.frequency = option }
                }
            }
        }
    }
    private var intensity: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("How hard, usually?").font(.headline)
            LazyVGrid(columns: columns(3), spacing: 10) {
                ForEach(ExerciseIntensity.allCases) { option in
                    FirstRunPill(title: intensityTitle(option), caption: intensityCaption(option), selected: draft.habits.intensity == option) {
                        draft.habits.intensity = option
                    }
                }
            }
        }
    }
    private var duration: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("For how long?").font(.headline)
            LazyVGrid(columns: columns(2), spacing: 10) {
                ForEach(ExerciseDuration.allCases) { option in
                    FirstRunPill(title: option == .under30 ? "Under 30 min" : "30 min or more", selected: draft.habits.duration == option) {
                        draft.habits.duration = option
                    }
                }
            }
        }
    }
    private func frequencyTitle(_ frequency: ExerciseFrequency) -> String {
        switch frequency {
        case .lessThanWeekly: "Rarely"
        case .weekly: "Once a week"
        case .twoOrThree: "2–3 times"
        case .almostDaily: "Almost daily"
        }
    }
    private func intensityTitle(_ intensity: ExerciseIntensity) -> String {
        switch intensity { case .easy: "Easy"; case .breathingHard: "Breathing hard"; case .nearExhaustion: "All out" }
    }
    private func intensityCaption(_ intensity: ExerciseIntensity) -> String {
        switch intensity { case .easy: "No heavy breathing"; case .breathingHard: "Out of breath, sweating"; case .nearExhaustion: "Near exhaustion" }
    }
}
