import SwiftUI

/// The next step and the main goal beside the current cardio age (Today and Progress).
/// Goals are aims: no dates or predictions.
struct CardioGoalRow: View {
    @Environment(EleRunStore.self) private var store
    @State private var changing = false
    var showsCheck = false

    var body: some View {
        if let goals = store.cardioGoals {
            VStack(alignment: .leading, spacing: Space.x12) {
                HStack(alignment: .top, spacing: Space.x12) {
                    if let next = goals.next {
                        stat("Next step", value: FitnessScience.ageLabel(Double(next)))
                    }
                    stat(goals.allReached ? "Goal reached" : "Main goal", value: FitnessScience.ageLabel(Double(goals.main)))
                    Spacer(minLength: 0)
                    Button("Change goal") { changing = true }
                        .font(RunType.footnote).foregroundStyle(RunStyle.accentText).minimumTapTarget()
                        .accessibilityIdentifier("cardio.changeGoal")
                }
                if showsCheck, let check = FitnessCheckMessage.latest(store) {
                    Text(check).font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .sheet(isPresented: $changing) { CardioGoalSheet() }
            .accessibilityIdentifier("cardio.goal")
        }
    }

    private func stat(_ title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(RunType.caption).foregroundStyle(RunStyle.secondaryText)
            HStack(alignment: .firstTextBaseline, spacing: Space.x4) {
                Text(value).font(.title3.weight(.semibold)).monospacedDigit().foregroundStyle(RunStyle.primaryText)
                Text("years").font(RunType.caption).foregroundStyle(RunStyle.secondaryText)
            }
        }.accessibilityElement(children: .combine)
    }
}

/// Choose the cardio age to aim for. The default follows the person's age.
struct CardioGoalSheet: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var goal = CardioGoals.top

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: Space.x20) {
                Text("Your main goal is the cardio age you aim for. Once reached, the next goals are 5 and 10 years below it, never under 25.")
                    .font(RunType.subheadline).foregroundStyle(RunStyle.secondaryText)
                Stepper(value: $goal, in: CardioGoals.bottom...CardioGoals.top) {
                    HStack(alignment: .firstTextBaseline, spacing: Space.x4) {
                        Text(FitnessScience.ageLabel(Double(goal))).font(RunType.stat).monospacedDigit()
                        Text("years").font(RunType.subheadline).foregroundStyle(RunStyle.secondaryText)
                    }
                }.accessibilityLabel("Main goal").accessibilityValue("\(goal) years")
                Button("Use my age (\(store.profile.age))") { goal = CardioGoals.clamped(store.profile.age) }
                    .buttonStyle(SecondaryButtonStyle())
                Spacer(minLength: 0)
            }.padding(Space.x20)
                .navigationTitle("Cardio age goal").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            store.setCardioGoal(goal == CardioGoals.clamped(store.profile.age) ? nil : goal)
                            dismiss()
                        }
                    }
                }
        }
        .presentationDetents([.medium])
        .onAppear { goal = CardioGoals.clamped(store.preferences.cardioGoal ?? store.profile.age) }
    }
}

/// What the latest guided fitness check means for the plan.
enum FitnessCheckMessage {
    @MainActor static func latest(_ store: EleRunStore) -> String? {
        let reviews = store.fitnessReviews
        guard let review = reviews.last, review.outcome != .first,
              store.state.fitnessResults.filter({ $0.fieldTest != nil }).max(by: { $0.date < $1.date })?.date == review.date
        else { return nil }
        return text(review, reviews: reviews, outlook: store.cardioOutlook, goals: store.cardioGoals)
    }

    static func text(_ review: FitnessCheckReview, reviews: [FitnessCheckReview], outlook: CardioOutlook,
                     goals: CardioGoals?) -> String {
        let method = review.kind.title.lowercased()
        switch review.outcome {
        case .first:
            return ""
        case .better:
            guard let goals else { return "Better than your last \(method) check." }
            let gap = goals.current - goals.main
            return gap > 0 ? "Better than your last \(method) check: \(gap) \(gap == 1 ? "year" : "years") to your goal of \(goals.main)."
                : "Better than your last \(method) check: goal of \(goals.main) reached."
        case .same:
            let previous = reviews.dropLast().last { $0.outcome != .first }
            let twice = previous?.outcome == .same
            if outlook.phase == .build {
                let activity = outlook.kind == .walkRun ? "jog" : "walk"
                return "About the same as your last \(method) check. Build continues until you can \(activity) \(outlook.baseMinutes) minutes without stopping; a steady base comes first."
            }
            guard twice else { return "About the same as your last \(method) check." }
            if outlook.weekly >= 2 { return "About the same twice in a row: a second interval session each week." }
            if !review.mostFinished || previous?.mostFinished == false {
                return "About the same twice in a row, with planned sessions missed. Regular sessions come first."
            }
            guard outlook.plateau else { return "About the same as your last \(method) check." }
            if outlook.runDays < 3 { return "About the same twice in a row. A second interval session needs 3 or more run days a week." }
            return "About the same twice in a row. A second interval session starts once interval sessions aren't rated Hard or Too much."
        case .worse:
            let base = "Lower than your last \(method) check."
            if review.hadBreak { return "\(base) There was a break. Recheck after 2 more weeks of regular sessions." }
            if !review.mostFinished {
                return "\(base) Some planned sessions were missed. Recheck after 2 more weeks of regular sessions."
            }
            return "\(base) Results vary from day to day; the plan stays the same."
        }
    }
}
