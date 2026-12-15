import Foundation
import Observation

/// What Today says about the session, the week and the cardio age. Reads the saved data and
/// the plan; never changes a plan, a saved reason or a result.
enum TodayReading {
    // MARK: Today's session

    /// Workout time that counts as a session on Today.
    static let sessionSeconds = 600.0

    /// The lines that explain the session: what it does for cardio age, and the plan's reason.
    /// Some are too important to sit behind "Why this session".
    struct Why: Equatable {
        var cardio: String
        var reason: String
        var showsCardio: Bool
        var showsReason: Bool
        /// Nothing is left to open when the card already shows both.
        var hasMore: Bool { !showsCardio || !showsReason }
    }

    static func why(_ plan: TrainingPlan, state: SavedState, outlook: CardioOutlook, now: Date = .now) -> Why {
        let history = plan.configuration.map {
            TrainingHistory(state: state, at: now, configuration: $0, calendar: .current)
        }
        let phase = plan.cardioPhase ?? outlook.phase
        return Why(cardio: outlook.line(for: plan), reason: reason(plan, history: history),
                   showsCardio: outlook.intervalsOff && phase != .build && !plan.isInterval,
                   showsReason: changed(plan, history: history))
    }

    /// Eased, after a break, with symptoms, or repeated because recent sessions felt hard
    /// (saved as a plain hold, so the history has to say so).
    private static func changed(_ plan: TrainingPlan, history: TrainingHistory?) -> Bool {
        switch plan.adjustment {
        case .easier, .returning, .recoveryWalk, .symptoms: return true
        case .hold, nil: return history.map { !plan.isInterval && ($0.lastHard || $0.repeatedHard) } ?? false
        case .starting, .increase: return false
        }
    }

    /// The plan's own reason, or how much jogging it adds to the session it builds on.
    static func reason(_ plan: TrainingPlan, history: TrainingHistory?) -> String {
        if let added = addedJogging(plan, history: history) {
            return "\(moreJogging(added)) than last time, within the 10% guide."
        }
        let reason = plan.reason.trimmingCharacters(in: .whitespacesAndNewlines)
        return reason.isEmpty ? "Keep every jog easy enough to talk." : reason
    }

    /// Seconds of jogging a stepped-up session adds to the last session it builds on.
    static func addedJogging(_ plan: TrainingPlan, history: TrainingHistory?) -> Int? {
        guard plan.adjustment == .increase, !plan.isInterval, let last = history?.lastPlan else { return nil }
        let added = Int((plan.jogSeconds - last.jogSeconds).rounded())
        return added > 0 ? added : nil
    }

    static func moreJogging(_ seconds: Int) -> String {
        let minutes = seconds / 60, rest = seconds % 60
        if minutes == 0 { return "\(seconds) more \(seconds == 1 ? "second" : "seconds") of jogging" }
        if rest == 0 { return "\(minutes) more \(minutes == 1 ? "minute" : "minutes") of jogging" }
        return "\(minutes) min \(rest) sec more jogging"
    }

    // MARK: This week

    struct WeekSessions: Equatable {
        /// Different days this week with a workout of 10 minutes or more. A moved one still counts.
        var days: Int
        var planned: Int
        var done: Int { min(days, planned) }
        var text: String { "\(done) of \(planned) \(planned == 1 ? "session" : "sessions")" }
        /// The top of Today, beside one small bar per planned session.
        var week: String { "\(done) of \(planned) this week" }
    }

    static func weekSessions(_ state: SavedState, now: Date = .now, calendar: Calendar = .current) -> WeekSessions {
        let week = MondayWeek.containing(now, calendar: calendar)
        let days = Set(state.workouts.filter {
            week.contains($0.date) && $0.date < week.end && counts($0)
        }.map { calendar.startOfDay(for: $0.date) })
        return WeekSessions(days: days.count, planned: Set((state.profile.runDays ?? [2, 4, 6]).filter { (1...7).contains($0) }).count)
    }

    static func counts(_ workout: WorkoutRecord) -> Bool {
        workout.seconds.isFinite && workout.seconds >= sessionSeconds
    }

    // MARK: Done today

    /// One sentence on what today's workout did, from the engine's counter and the next
    /// planned session. Nil for sample data and workouts under 10 minutes.
    static func outcome(_ workout: WorkoutRecord, state: SavedState, cardio: CardioStatus? = nil,
                        now: Date = .now, calendar: Calendar = .current) -> String? {
        guard !state.isDemo, counts(workout) else { return nil }
        let counted = "This session counted."
        let week = weekSessions(state, now: now, calendar: calendar)
        guard state.preferences?.planPaused != true, week.planned > 0, week.days <= week.planned else { return counted }
        switch nextStep(workout, state: state, cardio: cardio, now: now, calendar: calendar) {
        case .addsJogging: return "\(counted) Your next one adds jogging."
        case .oneMore: return "\(counted) One more adds jogging."
        case nil: return "\(counted) That's \(week.done) of \(week.planned) this week."
        }
    }

    private enum NextStep { case addsJogging, oneMore }

    private static func nextStep(_ workout: WorkoutRecord, state: SavedState, cardio: CardioStatus?,
                                 now: Date, calendar: Calendar) -> NextStep? {
        // Interval sessions, easy walks and Hard ratings don't move the jogging forward.
        guard let done = workout.training?.plan, !done.isInterval, done.configuration?.kind == .walkRun,
              (workout.training?.feeling ?? .justRight).rawValue <= WorkoutFeeling.justRight.rawValue,
              let next = nextPlannedDay(state, after: now, calendar: calendar) else { return nil }
        let plan = TrainingEngine.plan(state: state, at: next, cardio: cardio)
        guard !plan.isInterval, let configuration = plan.configuration, configuration.kind == .walkRun else { return nil }
        let history = TrainingHistory(state: state, at: now, configuration: configuration, calendar: calendar)
        if addedJogging(plan, history: history) != nil { return .addsJogging }
        // The plan repeats only because it's waiting for one more finished session.
        guard plan.adjustment == .hold, plan.jogSeconds < plan.mainSeconds,
              history.comfortableAtDose == TrainingHistory.sessionsPerStep - 1,
              !history.lastHard, !history.repeatedHard,
              !history.distanceAlreadyIncreased, !history.terrainAlreadyIncreased else { return nil }
        return .oneMore
    }

    /// The next scheduled run day after today.
    private static func nextPlannedDay(_ state: SavedState, after now: Date, calendar: Calendar) -> Date? {
        let runDays = Set(state.profile.runDays ?? [2, 4, 6]), today = calendar.startOfDay(for: now)
        return (1...7).lazy.compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
            .first { runDays.contains(calendar.component(.weekday, from: $0)) }
    }

    // MARK: The top of Today

    /// The top-left spot goes to the first that applies.
    enum Corner: Equatable { case sample, setUp, checkIn, date }

    static func corner(isDemo: Bool, needsSetup: Bool, checkInDone: Bool) -> Corner {
        if isDemo { return .sample }
        if needsSetup { return .setUp }
        return checkInDone ? .date : .checkIn
    }

    static func goal(_ goals: CardioGoals) -> String { goals.allReached ? "Goal reached" : "Goal \(goals.main)" }

    /// The scene in one sentence: "Cardio age 54, 12 years above your age. Goal 42."
    static func spokenAge(_ age: Double?, comparison: CardioComparison?, isEstimate: Bool, goal: String?) -> String {
        guard let age, let comparison else { return "Cardio age unavailable. Complete your profile for an estimate." }
        let words = comparison.text.prefix(1).lowercased() + comparison.text.dropFirst()
        return "Cardio age \(FitnessScience.ageLabel(age))\(isEstimate ? ", profile estimate" : ""), \(words)."
            + (goal.map { " \($0)." } ?? "")
    }

    // MARK: Rest day

    /// "Next: Walk & jog, Friday"
    static func next(_ day: UpcomingDay?) -> String {
        guard let day else { return "No workout planned today." }
        return "Next: \(day.name), \(day.date.formatted(.dateTime.weekday(.wide)))"
    }

    // MARK: The cardio age

    /// The result behind the number in plain words: "One-mile walk · Dec 10".
    static func source(_ result: FitnessResult, now: Date = .now) -> String {
        "\(result.fieldTest?.kind.title ?? result.source) · \(day(result.date, now: now))"
    }

    enum Number: Equatable {
        /// Apple Health has given EleRun a VO₂ max: a workout with an Apple Watch can bring a new one.
        case appleHealth
        case measured(nextCheck: Date?)
        case estimate
    }

    /// What moves the number. During a safety hold it never says a check is due.
    static func moves(_ number: Number, safetyHold: Bool = false, now: Date = .now) -> String {
        switch number {
        case .appleHealth: return "A fitness check or a new Apple Health VO₂ max moves this."
        case .estimate, .measured(nextCheck: nil): return "Workouts don't move this. A fitness check does."
        case .measured(let next?):
            if next > now { return "Workouts don't move this. Your next check does, \(day(next, now: now))." }
            return safetyHold ? "Workouts don't move this. A fitness check does."
                : "Workouts don't move this. Your check is due."
        }
    }

    /// "Dec 10", with the year once the month alone could be unclear.
    private static func day(_ date: Date, now: Date) -> String {
        let style = Date.FormatStyle.dateTime.month(.abbreviated).day()
        return date.formatted(abs(now.timeIntervalSince(date)) > 300 * 86_400 ? style.year() : style)
    }
}

/// How often someone picked the session over a due fitness check. After three times Today
/// stops leading with that check; the next one starts over.
struct CheckSkips: Codable, Equatable {
    static let most = 3
    private(set) var due: Date
    private(set) var count: Int
    private(set) var last: Date

    static func leads(_ skips: CheckSkips?, due: Date, now: Date = .now, calendar: Calendar = .current) -> Bool {
        guard due <= now else { return false }
        guard let skips, skips.due == due else { return true }
        return skips.count < most && !calendar.isDate(skips.last, inSameDayAs: now)
    }

    static func skipping(_ skips: CheckSkips?, due: Date, now: Date = .now) -> CheckSkips {
        CheckSkips(due: due, count: (skips?.due == due ? skips?.count ?? 0 : 0) + 1, last: now)
    }
}

/// Kept on this phone in UserDefaults like DataExportRecord, so it never travels in a backup.
@MainActor @Observable
final class CheckSkipRecord {
    private static let key = "elerun.checkSkips-v1"
    @ObservationIgnored private let defaults: UserDefaults
    private var skips: CheckSkips?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        skips = defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(CheckSkips.self, from: $0) }
    }

    func leads(due: Date) -> Bool { CheckSkips.leads(skips, due: due) }

    func skip(due: Date) {
        skips = CheckSkips.skipping(skips, due: due)
        defaults.set(try? JSONEncoder().encode(skips), forKey: Self.key)
    }

    func reset() {
        skips = nil
        defaults.removeObject(forKey: Self.key)
    }
}

extension EleRunStore {
    /// When today's check leads over the planned session: measured results only, never on
    /// sample data. Rest days, a paused plan and a safety hold come first on Today.
    var leadingCheck: Date? {
        guard !state.isDemo, let due = nextCheck, checkSkips.leads(due: due) else { return nil }
        return due
    }
    var nextCheck: Date? { FitnessChecks.nextCheck(latest: fitnessResults.last, reviews: fitnessReviews) }
    var weekSessions: TodayReading.WeekSessions { TodayReading.weekSessions(state) }
    var todayCorner: TodayReading.Corner {
        TodayReading.corner(isDemo: state.isDemo, needsSetup: needsProfileSetup, checkInDone: currentCheckIn != nil)
    }
    /// What moves the cardio age, or nil without one.
    var movesCardioAge: String? {
        guard cardioAge != nil else { return nil }
        let number: TodayReading.Number = !healthFitnessResults.isEmpty ? .appleHealth
            : isProfileEstimate ? .estimate : .measured(nextCheck: nextCheck)
        return TodayReading.moves(number, safetyHold: safetyHold)
    }
}
