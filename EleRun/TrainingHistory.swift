import Foundation

/// Saved observations, not a readiness score or a physiological model.
struct TrainingConfiguration: Codable, Equatable {
    var kind: WorkoutKind
    var minutes: Int
    var days: [Int]
}

enum TrainingAdjustment: String, Codable {
    case starting, increase, hold, easier, returning, recoveryWalk, symptoms
}

struct TrainingHistory {
    let calendar: Calendar
    let date: Date
    let configuration: TrainingConfiguration
    let workouts: [WorkoutRecord]
    let checkIn: WeeklyCheckIn?
    let plans: [WorkoutRecord]
    let anchor: Date
    let weekStart: Date

    init(state: SavedState, at date: Date, configuration: TrainingConfiguration, calendar: Calendar) {
        self.calendar = calendar
        self.date = date
        self.configuration = configuration
        workouts = state.workouts.filter { $0.date <= date && $0.seconds.isFinite && $0.seconds > 0 }
            .sorted { $0.date > $1.date }
        checkIn = state.checkIns.filter { $0.date <= date }.max { $0.date < $1.date }
        // A changed time/type/schedule starts a new conservative introduction. Old data stays intact.
        var matching: [WorkoutRecord] = []
        for workout in workouts {
            guard let saved = workout.training?.plan?.configuration else { continue }
            guard saved == configuration else { break }
            matching.append(workout)
        }
        plans = matching
        anchor = calendar.startOfDay(for: matching.last?.date ?? date)
        let days = max(0, calendar.dateComponents([.day], from: anchor, to: calendar.startOfDay(for: date)).day ?? 0)
        weekStart = calendar.date(byAdding: .day, value: (days / 7) * 7, to: anchor) ?? anchor
    }

    var recent: [WorkoutRecord] { workouts.filter { $0.date >= day(-14) } }
    var priorWeek: [WorkoutRecord] {
        let start = calendar.date(byAdding: .day, value: -7, to: weekStart) ?? weekStart
        return workouts.filter { $0.date >= start && $0.date < weekStart }
    }
    var lastPlan: TrainingPlan? {
        // Ignore old forced walking plans when the user chooses Walk & Jog.
        // Keep the original records unchanged; they must not seed a zero-jog future.
        plans.compactMap { $0.training?.plan }.first { plan in
            guard plan.adjustment != .recoveryWalk, plan.adjustment != .symptoms,
                  plan.mainSeconds.isFinite, plan.mainSeconds > 0,
                  plan.jogSeconds.isFinite else { return false }
            return configuration.kind == .walk || plan.jogSeconds > 0
        }
    }
    var introducing: Bool {
        (calendar.dateComponents([.day], from: anchor, to: date).day ?? 0) < 14
    }
    var hasWarnings: Bool {
        guard let checkIn else { return false }
        return checkIn.warningSymptoms || checkIn.chestPain == true || checkIn.dizziness == true || checkIn.movementPain == true
    }
    var poorRecovery: Bool {
        guard let checkIn, checkIn.date >= day(-7) else { return false }
        return checkIn.energy <= 2 || (checkIn.overall ?? 3) <= 2 || checkIn.recovery == "Tired"
    }
    var recoveryReported: Bool {
        guard let checkIn, checkIn.date >= day(-7) else { return false }
        return !hasWarnings && !poorRecovery && ["Fresh", "Okay"].contains(checkIn.recovery)
    }
    var difficultRecently: Bool {
        recent.contains { $0.training?.feeling == .hard || $0.training?.feeling == .tooMuch }
    }
    var vigorousRecently: Bool { recent.contains { $0.effort == .vigorous } }
    var incompleteRecently: Bool {
        recent.contains { workout in
            guard let feedback = workout.training else { return false }
            return workout.seconds.rounded() < feedback.plannedSeconds.rounded()
        }
    }
    var returning: Bool {
        guard let last = workouts.first else { return false }
        let daysAway = calendar.dateComponents([.day], from: calendar.startOfDay(for: last.date), to: date).day ?? 0
        // A normal rest interval is not a missed workout. No calendar catch-up sessions.
        return daysAway >= 3 && scheduledDates(from: max(last.date, day(-14)), to: date).contains {
            !calendar.isDate($0, inSameDayAs: last.date) && !attended($0, in: workouts)
        }
    }
    var missedRecently: Bool {
        let start = max(anchor, day(-7))
        return scheduledDates(from: start, to: date).contains { !attended($0, in: workouts) }
    }
    var consistentPriorWeek: Bool {
        let start = calendar.date(byAdding: .day, value: -7, to: weekStart) ?? weekStart
        let expected = scheduledDates(from: start, to: weekStart)
        return !expected.isEmpty && expected.allSatisfy { day in
            priorWeek.contains { workout in
                guard calendar.isDate(workout.date, inSameDayAs: day),
                      let feedback = workout.training,
                      feedback.plan?.configuration == configuration,
                      let feeling = feedback.feeling else { return false }
                return feeling.rawValue <= WorkoutFeeling.justRight.rawValue && workout.effort != .vigorous &&
                    workout.seconds.rounded() >= feedback.plannedSeconds.rounded()
            }
        }
    }
    var increasedThisWeek: Bool {
        plans.contains { $0.date >= weekStart && $0.training?.plan?.adjustment == .increase }
    }
    var distanceAlreadyIncreased: Bool {
        volumeAlreadyIncreased(terrainAdjusted: false)
    }
    var terrainAlreadyIncreased: Bool {
        !distanceAlreadyIncreased && volumeAlreadyIncreased(terrainAdjusted: true)
    }
    private func volumeAlreadyIncreased(terrainAdjusted: Bool) -> Bool {
        let latest = recent.filter { $0.date >= day(-7) }
        let earlier = recent.filter { $0.date < day(-7) }
        // Terrain can hold progression, never create guideline minutes or change reported intensity.
        let load: (WorkoutRecord) -> Double? = {
            terrainAdjusted ? $0.terrainLoadKM : $0.completedDistanceKM
        }
        guard !latest.isEmpty, !earlier.isEmpty,
              latest.allSatisfy({ (load($0) ?? 0) > 0 }),
              earlier.allSatisfy({ (load($0) ?? 0) > 0 }) else { return false }
        let before = earlier.reduce(0) { $0 + (load($1) ?? 0) }
        let after = latest.reduce(0) { $0 + (load($1) ?? 0) }
        return after > before * TrainingEngine.weeklyCeiling
    }

    func jogSeconds(_ workout: WorkoutRecord) -> Double {
        guard let plan = workout.training?.plan else { return 0 }
        var remaining = max(0, min(workout.seconds, plan.totalSeconds))
        var jog = 0.0
        for phase in plan.phases {
            let observed = min(remaining, phase.seconds)
            if phase.title == "Easy jog" { jog += observed }
            remaining = max(0, remaining - phase.seconds)
        }
        return jog
    }
    private func day(_ offset: Int) -> Date {
        calendar.date(byAdding: .day, value: offset, to: date) ?? date
    }
    private func attended(_ day: Date, in records: [WorkoutRecord]) -> Bool {
        records.contains { calendar.isDate($0.date, inSameDayAs: day) }
    }
    private func scheduledDates(from start: Date, to end: Date) -> [Date] {
        var day = calendar.startOfDay(for: start)
        let end = calendar.startOfDay(for: end)
        var result: [Date] = []
        while day < end {
            if configuration.days.contains(calendar.component(.weekday, from: day)) { result.append(day) }
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return result
    }
}
