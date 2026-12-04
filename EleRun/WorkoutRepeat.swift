import Foundation

extension TrainingPlan {
    /// The saved intervals are authoritative, including older forced-walk plans.
    var workoutKind: WorkoutKind { jogSeconds > 0 ? .walkRun : .walk }
}

extension WorkoutRecord {
    /// Reuse an actual saved structure, never reconstruct intervals from stage numbers,
    /// a user-edited title, effort or distance. Legacy entries can open the normal chooser.
    var repeatPlan: TrainingPlan? {
        guard var plan = training?.plan,
              !plan.phases.isEmpty,
              Set(plan.phases.map(\.id)).count == plan.phases.count,
              plan.phases.allSatisfy({ $0.seconds.isFinite && $0.seconds > 0 }),
              plan.totalSeconds.isFinite, plan.totalSeconds > 0 else { return nil }
        plan.reason = "Repeating your saved workout with the same intervals and timings. This is a new, separate session."
        // A repeat is not another automatic progression increase.
        plan.adjustment = .hold
        let kind = plan.workoutKind
        plan.configuration?.kind = kind
        return plan
    }
}
