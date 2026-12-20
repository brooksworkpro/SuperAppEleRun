import Foundation

/// Read the selected plan alongside the last prescription of the same kind. The runner's
/// actual time, including a session stopped early, must never become the "before" value.
struct SessionCoaching {
    struct Change: Equatable {
        enum Metric: String {
            case jogging = "Jog time"
            case longest = "Longest jog"
            case duration = "Session length"
        }

        let metric: Metric
        let before: Double
        let after: Double
        var difference: Double { after.rounded() - before.rounded() }
        var addsJogging: Bool { metric == .jogging && difference > 0 }

        init?(_ previous: TrainingPlan, _ next: TrainingPlan) {
            guard let kind = next.configuration?.kind, previous.configuration?.kind == kind,
                  !previous.isInterval, !next.isInterval,
                  [previous, next].allSatisfy({ plan in
                      plan.adjustment != .symptoms && plan.adjustment != .recoveryWalk &&
                      plan.totalSeconds > 0 && plan.totalSeconds < Double(Int.max) &&
                      plan.phases.allSatisfy { $0.seconds > 0 }
                  }) else { return nil }
            if kind == .walkRun, previous.jogSeconds.rounded() != next.jogSeconds.rounded() {
                metric = .jogging
                before = previous.jogSeconds
                after = next.jogSeconds
            } else if kind == .walkRun, let prior = Self.longest(previous), let upcoming = Self.longest(next),
                      prior.rounded() != upcoming.rounded() {
                metric = .longest
                before = prior
                after = upcoming
            } else if previous.totalSeconds.rounded() != next.totalSeconds.rounded() {
                metric = .duration
                before = previous.totalSeconds
                after = next.totalSeconds
            } else {
                return nil
            }
        }

        private static func longest(_ plan: TrainingPlan) -> Double? {
            plan.phases.filter { $0.resolvedKind == .jog }.map(\.seconds).max()
        }
    }

    let reason: String
    let change: Change?
    let effortCue: String?

    init(_ plan: TrainingPlan, state: SavedState, at date: Date = .now, after savedID: UUID? = nil) {
        effortCue = plan.adjustment == .symptoms ? nil : plan.phases.first(where: \.isHard)?.cue
        guard !state.isDemo, !plan.isInterval, plan.adjustment != .symptoms,
              let config = plan.configuration else {
            reason = plan.reason
            change = nil
            return
        }
        let history = TrainingHistory(state: state, at: min(date, .now), configuration: config, calendar: .current)
        if let last = history.lastSession, savedID == nil || savedID == last.id, let prior = last.training?.plan {
            change = Change(prior, plan)
        } else {
            change = nil
        }
        // Use the same explanation for a future preview and the preparation screen.
        let lastType = config.kind == .walkRun ? "walk & jog" : "walk"
        switch plan.adjustment {
        case .easier:
            if history.poorRecovery {
                reason = "Your check-in points to an easier session."
            } else if history.lastTooMuch {
                reason = "You rated your last \(lastType) “Too much”, so this one eases back."
            } else {
                reason = "You stopped early on your last \(lastType). This session eases back."
            }
        case .hold where history.lastHard:
            reason = "You rated your last \(lastType) “Hard”. The plan is holding steady."
        case .hold where history.repeatedHard:
            reason = "Your recent effort ratings put the next increase on hold."
        case .hold where history.distanceAlreadyIncreased:
            reason = "You’ve covered more distance recently. The plan is holding steady."
        case .hold where history.terrainAlreadyIncreased:
            reason = "You’ve done more climbing recently. The plan is holding steady."
        case .hold where config.kind == .walkRun && plan.jogSeconds < plan.mainSeconds &&
                history.comfortableAtDose < TrainingHistory.sessionsPerStep:
            reason = "\(history.comfortableAtDose) of \(TrainingHistory.sessionsPerStep) sessions counted toward more jogging."
        case .increase where change?.addsJogging == true:
            reason = "You’ve completed the sessions needed for a little more jogging."
        default:
            reason = plan.reason
        }
    }
}

/// An optional preview on a fresh save. Reading it never starts or schedules a workout.
struct NextSessionPreview {
    let day: UpcomingDay
    let plan: TrainingPlan
    let coaching: SessionCoaching

    init?(after workout: WorkoutRecord, state: SavedState, cardio: CardioStatus? = nil,
          nextCheck: Date? = nil, now: Date = .now) {
        guard workout.training?.plan != nil, state.activeSession == nil,
              Calendar.current.isDate(workout.date, inSameDayAs: now),
              state.workouts.max(by: { $0.date < $1.date })?.id == workout.id,
              let next = UpcomingDays.list(state, cardio: cardio, nextCheck: nextCheck, limit: 1, now: now).first else { return nil }
        let upcoming = TrainingEngine.plan(state: state, at: next.date, cardio: cardio)
        guard upcoming.adjustment != .symptoms else { return nil }
        day = next
        plan = upcoming
        coaching = SessionCoaching(upcoming, state: state, at: now, after: workout.id)
    }
}
