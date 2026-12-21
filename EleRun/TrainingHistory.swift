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
    /// Finished, comfortable sessions at the current dose before the next one adds jogging.
    static let sessionsPerStep = 2
    /// Days of finished sessions whose most jogging caps the next planned session.
    static let capWindowDays = 30

    let calendar: Calendar
    let date: Date
    let configuration: TrainingConfiguration
    let workouts: [WorkoutRecord]
    let checkIn: WeeklyCheckIn?
    let plans: [WorkoutRecord]
    /// When the starting level was last set: Walk & jog starts again from there.
    let restart: Date?

    init(state: SavedState, at date: Date, configuration: TrainingConfiguration, calendar: Calendar) {
        self.calendar = calendar
        self.date = date
        self.configuration = configuration
        workouts = state.workouts.filter { $0.date <= date && $0.seconds.isFinite && $0.seconds > 0 }
            .sorted { $0.date > $1.date }
        checkIn = state.checkIns.filter { $0.date <= date }.max { $0.date < $1.date }
        // Progress belongs to the workout type. Other workout types, extra sessions and
        // changes to run days or session length never restart it; only setting the starting
        // level restarts Walk & jog. Old data stays intact.
        let restart = configuration.kind == .walkRun ? state.preferences?.startingJog?.setAt : nil
        self.restart = restart
        plans = workouts.filter { workout in
            workout.training?.plan?.configuration?.kind == configuration.kind && restart.map { workout.date >= $0 } != false
        }
    }

    var recent: [WorkoutRecord] { workouts.filter { $0.date >= day(-14) } }
    /// The latest saved plan of this type that progression builds on.
    /// Eased sessions and interval sessions are one-offs, and old forced walks or symptom
    /// holds never seed a future plan. The original records stay unchanged.
    var lastPlan: TrainingPlan? {
        plans.compactMap { $0.training?.plan }.first { plan in
            guard !plan.isInterval, plan.adjustment != .recoveryWalk, plan.adjustment != .symptoms, plan.adjustment != .easier,
                  plan.mainSeconds.isFinite, plan.mainSeconds > 0,
                  plan.jogSeconds.isFinite else { return false }
            return configuration.kind == .walk || plan.jogSeconds > 0
        }
    }
    /// Finished sessions at the current dose that weren't rated Hard or Too much (a missing
    /// rating counts as Just right). The dose starts at the latest step up, step back or start;
    /// one-off eased sessions and interval sessions don't count. Plans from the earlier weekly rules never count,
    /// so an existing journal keeps its current session until two new sessions are finished.
    var comfortableAtDose: Int {
        let changes: Set<TrainingAdjustment> = [.increase, .returning, .starting]
        let start = plans.first { $0.training?.plan?.adjustment.map(changes.contains) == true }?.date
        let oneOffs: Set<TrainingAdjustment> = [.easier, .symptoms, .recoveryWalk]
        return plans.filter { workout in
            guard let plan = workout.training?.plan, !plan.isInterval,
                  (plan.progressionRules ?? 0) >= TrainingEngine.progressionRules,
                  start.map({ workout.date >= $0 }) != false,
                  plan.adjustment.map(oneOffs.contains) != true else { return false }
            let feeling = workout.training?.feeling ?? .justRight
            return feeling.rawValue <= WorkoutFeeling.justRight.rawValue && completed(workout)
        }.count
    }
    /// The most jogging in one finished session in the past 30 days (since the starting level
    /// was set). Nil when there is none, as for a new profile.
    var mostRecentJog: Double? {
        let start = max(day(-Self.capWindowDays), restart ?? .distantPast)
        let jogs = workouts.filter { $0.date >= start && completed($0) }.map(jogSeconds).filter { $0 > 0 }
        return jogs.max()
    }
    /// The longest single jog in one finished session in the past 30 days (since a restart).
    var longestRecentJog: Double? {
        let start = max(day(-Self.capWindowDays), restart ?? .distantPast)
        let jogs = workouts.filter { $0.date >= start && completed($0) }.map(longestJog).filter { $0 > 0 }
        return jogs.max()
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
    func mainShare(_ workout: WorkoutRecord) -> Double? { Self.mainShare(workout) }
    static func mainShare(_ workout: WorkoutRecord) -> Double? {
        guard let plan = workout.training?.plan, plan.mainSeconds > 0, let warmUp = plan.phases.first else { return nil }
        let covered = min(max(0, workout.seconds - warmUp.seconds), plan.mainSeconds)
        return covered / plan.mainSeconds
    }
    /// Stopping during the cool-down, or a few seconds early, still counts as finished.
    func completed(_ workout: WorkoutRecord) -> Bool { Self.isFinished(workout) }
    static func isFinished(_ workout: WorkoutRecord) -> Bool {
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
        return after > before * TrainingEngine.volumeHoldRatio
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
    /// The longest jog phase the saved time covered.
    func longestJog(_ workout: WorkoutRecord) -> Double { longestPhase(workout, kind: .jog) }
    /// The longest phase of this kind the saved time covered.
    func longestPhase(_ workout: WorkoutRecord, kind: PhaseKind) -> Double {
        guard let plan = workout.training?.plan else { return 0 }
        var remaining = max(0, min(workout.seconds, plan.totalSeconds))
        var longest = 0.0
        for phase in plan.phases {
            let observed = min(remaining, phase.seconds)
            if phase.resolvedKind == kind { longest = max(longest, observed) }
            remaining = max(0, remaining - phase.seconds)
        }
        return longest
    }
    private func day(_ offset: Int) -> Date {
        calendar.date(byAdding: .day, value: offset, to: date) ?? date
    }
    private func daysSince(_ earlier: Date) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: earlier), to: calendar.startOfDay(for: date)).day ?? 0
    }
}

/// Adjacent four-week periods in the runner's calendar. Uses workout
/// summaries only. Pace is total time over distance for matching plans.
struct TrainingWindows {
    struct Period {
        let days: Int
        let active: Double
        let longest: Double
        let isEmpty: Bool

        init(_ workouts: [WorkoutRecord], calendar: Calendar) {
            isEmpty = workouts.isEmpty
            days = Set(workouts.filter { $0.seconds >= 600 }.map { calendar.startOfDay(for: $0.date) }).count
            active = workouts.reduce(0) { $0 + $1.seconds }
            longest = workouts.map(\.seconds).max() ?? 0
        }
    }

    struct PacePair {
        let title: String
        let previous: Double
        let recent: Double
        let count: Int
    }

    private struct Block: Hashable {
        let kind: PhaseKind
        let hard: Bool
        let seconds: Double
    }
    private struct Sample {
        let structure: [Block]
        let meters: Double
        let seconds: Double
        let title: String
        let date: Date
        init?(_ workout: WorkoutRecord) {
            guard let capture = workout.capture, capture.mode == .outdoor,
                  workout.distanceWasEdited != true, capture.gaps == 0,
                  let recorded = capture.recordedSeconds, abs(recorded - workout.seconds) < 1,
                  let plan = workout.repeatPlan, abs(plan.totalSeconds - recorded) < 0.001,
                  capture.distanceMeters.isFinite, capture.distanceMeters >= 100,
                  capture.distanceMeters / recorded < 8,
                  abs((workout.completedDistanceKM ?? 0) * 1000 - capture.distanceMeters) <= 1 else { return nil }
            structure = plan.phases.map { Block(kind: $0.resolvedKind, hard: $0.isHard, seconds: $0.seconds) }
            meters = capture.distanceMeters
            seconds = recorded
            title = plan.title
            date = workout.date
        }
    }

    let previous: Period
    let recent: Period
    let pace: PacePair?

    init(_ workouts: [WorkoutRecord], now: Date, calendar: Calendar = .current) {
        let today = calendar.startOfDay(for: now)
        let split = calendar.date(byAdding: .day, value: -27, to: today) ?? today
        let first = calendar.date(byAdding: .day, value: -28, to: split) ?? split
        let valid = workouts.filter { $0.date >= first && $0.date <= now && $0.seconds > 0 && $0.seconds <= 86_400 }
        let old = valid.filter { $0.date < split }
        let new = valid.filter { $0.date >= split }
        previous = Period(old, calendar: calendar)
        recent = Period(new, calendar: calendar)
        let before = Dictionary(grouping: old.compactMap(Sample.init), by: \.structure)
        let recentSamples = new.compactMap(Sample.init)
        let after = Dictionary(grouping: recentSamples, by: \.structure)
        func secondsPerMeter(_ samples: [Sample]) -> Double {
            samples.reduce(0) { $0 + $1.seconds } / samples.reduce(0) { $0 + $1.meters }
        }
        var comparison: PacePair?
        for sample in recentSamples.sorted(by: { $0.date > $1.date }) {
            guard let a = before[sample.structure], let b = after[sample.structure], a.count >= 2, b.count >= 2 else { continue }
            comparison = PacePair(title: sample.title, previous: secondsPerMeter(a), recent: secondsPerMeter(b),
                                  count: a.count + b.count)
            break
        }
        pace = comparison
    }
}
