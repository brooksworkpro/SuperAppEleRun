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
    /// A planned session counts as finished once this share of its main block is done.
    static let completionShare = 0.85
    /// Days with no workout of any kind before the plan steps back.
    static let breakDays = 7
    /// Days since the last session of this workout type before the plan steps back.
    static let typeBreakDays = 14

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
        // Progress belongs to the workout type. Other workout types, extra sessions and
        // changes to run days or session length never restart it. Old data stays intact.
        plans = workouts.filter { $0.training?.plan?.configuration?.kind == configuration.kind }
        anchor = calendar.startOfDay(for: plans.last?.date ?? date)
        let days = max(0, calendar.dateComponents([.day], from: anchor, to: calendar.startOfDay(for: date)).day ?? 0)
        weekStart = calendar.date(byAdding: .day, value: (days / 7) * 7, to: anchor) ?? anchor
    }

    var recent: [WorkoutRecord] { workouts.filter { $0.date >= day(-14) } }
    var priorWeek: [WorkoutRecord] {
        let start = calendar.date(byAdding: .day, value: -7, to: weekStart) ?? weekStart
        return workouts.filter { $0.date >= start && $0.date < weekStart }
    }
    /// The latest saved plan of this type that progression builds on.
    /// Eased sessions are one-offs, and old forced walks or symptom holds never seed
    /// a future plan. The original records stay unchanged.
    var lastPlan: TrainingPlan? {
        plans.compactMap { $0.training?.plan }.first { plan in
            guard plan.adjustment != .recoveryWalk, plan.adjustment != .symptoms, plan.adjustment != .easier,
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
    /// A recent check-in may shorten today's session. It never gates progress.
    var poorRecovery: Bool {
        guard let checkIn, checkIn.date >= day(-7) else { return false }
        return checkIn.energy <= 2 || (checkIn.overall ?? 3) <= 2 || checkIn.recovery == "Tired"
    }

    /// Share of the planned main block (warm-up and cool-down excluded) the saved active time covered.
    func mainShare(_ workout: WorkoutRecord) -> Double? {
        guard let plan = workout.training?.plan, plan.mainSeconds > 0, let warmUp = plan.phases.first else { return nil }
        let covered = min(max(0, workout.seconds - warmUp.seconds), plan.mainSeconds)
        return covered / plan.mainSeconds
    }
    /// Stopping during the cool-down, or a few seconds early, still counts as finished.
    func completed(_ workout: WorkoutRecord) -> Bool {
        if let share = mainShare(workout) { return share >= Self.completionShare }
        guard let planned = workout.training?.plannedSeconds, planned > 0 else { return true }
        return workout.seconds >= planned * Self.completionShare
    }
    /// The most recent session of this workout type.
    var lastSession: WorkoutRecord? { plans.first }
    var lastTooMuch: Bool { lastSession?.training?.feeling == .tooMuch }
    var lastHard: Bool { lastSession?.training?.feeling == .hard }
    var lastIncomplete: Bool { lastSession.map { !completed($0) } ?? false }
    var repeatedHard: Bool {
        recent.filter { $0.training?.feeling == .hard || $0.training?.feeling == .tooMuch }.count >= 2
    }
    /// A real break: a week with no workout at all, or two weeks without this workout type.
    /// Ordinary rest days, a moved session or one missed session are not a break.
    var returning: Bool {
        guard let last = workouts.first else { return false }
        if daysSince(last.date) >= Self.breakDays { return true }
        guard let lastOfType = plans.first else { return false }
        return daysSince(lastOfType.date) >= Self.typeBreakDays
    }
    /// Consistency is judged by finished sessions per week, not exact weekdays, so a
    /// session moved by a day still counts. A missing rating counts as "Just right".
    var consistentPriorWeek: Bool {
        let start = calendar.date(byAdding: .day, value: -7, to: weekStart) ?? weekStart
        let expected = scheduledDates(from: start, to: weekStart).count
        guard expected > 0 else { return false }
        let comfortable = priorWeek.filter { workout in
            guard workout.training?.plan?.configuration?.kind == configuration.kind else { return false }
            let feeling = workout.training?.feeling ?? .justRight
            return feeling.rawValue <= WorkoutFeeling.justRight.rawValue && completed(workout)
        }
        return Set(comfortable.map { calendar.startOfDay(for: $0.date) }).count >= expected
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
            if phase.resolvedKind == .jog { jog += observed }
            remaining = max(0, remaining - phase.seconds)
        }
        return jog
    }
    private func day(_ offset: Int) -> Date {
        calendar.date(byAdding: .day, value: offset, to: date) ?? date
    }
    private func daysSince(_ earlier: Date) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: earlier), to: calendar.startOfDay(for: date)).day ?? 0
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
