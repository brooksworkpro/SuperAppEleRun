import SwiftUI

extension EleRunStore {
    /// Calendar-week consistency, using the same completion threshold as training,
    /// but deliberately ignoring ratings. No activity, plan or reward is changed.
    func qualifiesForFirstWeekTipAsk(after workoutID: UUID, hasTipped: Bool) -> Bool {
        guard !state.isDemo, state.activeSession == nil, !hasTipped,
              preferences.tipAskShown != true,
              (isColorwayReview || !UserDefaults.standard.bool(forKey: "elerun.tipAskShownOnDevice-v1")),
              let saved = state.workouts.first(where: { $0.id == workoutID }),
              weekInterval.contains(saved.date) else { return false }
        let calendar = Calendar.current
        let configuration = TrainingConfiguration(kind: preferredWorkout, minutes: sessionMinutes, days: runDays)
        let history = TrainingHistory(state: state, at: .now, configuration: configuration, calendar: calendar)
        let planned = history.workouts.filter { workout in
            guard let training = workout.training else { return false }
            return (training.plan?.totalSeconds ?? training.plannedSeconds) > 0
        }
        guard planned.contains(where: { $0.id == workoutID }), history.completed(saved) else { return false }
        let groups = Dictionary(grouping: planned) {
            calendar.dateInterval(of: .weekOfYear, for: $0.date)?.start ?? calendar.startOfDay(for: $0.date)
        }
        for start in groups.keys.sorted() {
            guard let sessions = groups[start],
                  let interval = calendar.dateInterval(of: .weekOfYear, for: start) else { continue }
            // A saved plan keeps that week's schedule even if today's settings change.
            let days = sessions.sorted { $0.date > $1.date }.compactMap { $0.training?.plan?.configuration?.days }.first ?? runDays
            var cursor = calendar.startOfDay(for: interval.start)
            var expected = 0
            while cursor < interval.end {
                if days.contains(calendar.component(.weekday, from: cursor)) { expected += 1 }
                guard let next = calendar.date(byAdding: .day, value: 1, to: cursor) else { break }
                cursor = next
            }
            guard expected > 0 else { continue }
            let completed = sessions.filter { history.completed($0) }
            let completedDays = Set(completed.map { calendar.startOfDay(for: $0.date) })
            guard completedDays.count >= expected else { continue }
            // Only the workout that first completed the first full week can ask.
            let earlierDays = Set(completed.filter { $0.id != workoutID }.map { calendar.startOfDay(for: $0.date) })
            return interval.start == weekInterval.start && earlierDays.count < expected
        }
        return false
    }

    func markFirstWeekTipAskShown() -> Bool {
        var updated = preferences
        updated.tipAskShown = true
        setPreferences(updated)
        guard preferences.tipAskShown == true else { return false }
        if !isColorwayReview { UserDefaults.standard.set(true, forKey: "elerun.tipAskShownOnDevice-v1") }
        return true
    }
}

struct FirstWeekTipAsk: View {
    let leaveTip: () -> Void
    let notNow: () -> Void
    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Image(systemName: "checkmark").font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(RunStyle.positiveText).frame(width: 72, height: 72)
                    .background(RadialGradient(colors: [RunStyle.goal.opacity(0.22), .clear], center: .center, startRadius: 8, endRadius: 36), in: Circle())
                    .accessibilityHidden(true)
                Text("First full week done").font(.title2.bold())
                Text("You finished every planned session this week. EleRun is free. If it's helping, a tip keeps it going.")
                    .font(RunType.subheadline).foregroundStyle(RunStyle.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Leave a tip", action: leaveTip).buttonStyle(PrimaryButtonStyle())
                    .accessibilityIdentifier("tips.firstWeek.leaveTip")
                Button("Not now", action: notNow).font(RunType.footnote)
                    .foregroundStyle(RunStyle.secondaryText).frame(minHeight: 44)
                    .accessibilityIdentifier("tips.firstWeek.notNow")
                Text("We'll only ask once.").font(RunType.caption).foregroundStyle(RunStyle.secondaryText)
            }.multilineTextAlignment(.center).padding(.horizontal, 24).padding(.top, 28).padding(.bottom, 20)
        }.scrollBounceBehavior(.basedOnSize).emberScreen()
            .presentationDetents([.medium, .large]).presentationDragIndicator(.visible)
            .accessibilityIdentifier("tips.firstWeek")
    }
}
