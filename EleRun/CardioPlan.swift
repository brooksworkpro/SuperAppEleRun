import Foundation

// EleRun's purpose: lower each person's cardio age to a good number, then keep building on
// it. Cardio age changes only from measured results (or the profile estimate), never from
// workouts. Goals are aims: nothing here predicts or promises when one will be reached.

/// Where the plan is on the way to a lower cardio age. Stored with each plan; missing in
/// plans saved before phases existed.
enum CardioPhase: String, Codable, Sendable {
    /// Regular easy sessions (the walk & jog progression) until a 20-minute base.
    case build
    /// The base plus hard interval sessions, aiming for the main goal.
    case raise
    /// The main goal reached: weekly intervals continue while aiming for the next goal.
    case keep

    var title: String {
        switch self {
        case .build: "Build"
        case .raise: "Raise"
        case .keep: "Keep"
        }
    }
}

/// Answers to the short readiness questions (the Cooper test's) before the first interval
/// session. Starting without answering counts as no to each.
struct IntervalScreening: Codable, Equatable {
    var date: Date
    var chest = false
    var fainting = false
    var medical = false
    /// Any yes: interval sessions stop and the app advises medical review.
    var concern: Bool { chest || fainting || medical }
}

/// The cardio age a plan works from: the latest measured result, otherwise the profile estimate.
struct CardioStatus: Equatable {
    var cardioAge: Double?
    var realAge: Int
    var chosenGoal: Int?

    init(cardioAge: Double?, realAge: Int, chosenGoal: Int?) {
        self.cardioAge = cardioAge
        self.realAge = realAge
        self.chosenGoal = chosenGoal
    }

    /// Saved data only (the store adds Apple Health readings through its own cardio age).
    init(state: SavedState, at date: Date = .now) {
        let latest = state.fitnessResults.filter { $0.isReliable && $0.date <= date }.max { $0.date < $1.date }
        let vo2 = latest?.vo2max ?? ProfileFitnessEstimate.vo2peak(state.profile)
        cardioAge = vo2.map { FitnessScience.cardioAge(vo2max: $0, sex: state.profile.referenceSex) }
        realAge = state.profile.currentAge(at: date)
        chosenGoal = state.preferences?.cardioGoal
    }

    var goals: CardioGoals? { cardioAge.flatMap { CardioGoals(cardioAge: $0, realAge: realAge, chosen: chosenGoal) } }
}

/// The next step and the main goal shown beside the current cardio age.
struct CardioGoals: Equatable {
    /// The bottom of the HUNT3 reference range (shown as ≤25). No goal goes below it.
    static let bottom = 25
    static let top = 75
    static let step = 5

    /// The current cardio age as shown, in whole years within the reference range.
    let current: Int
    /// The chosen goal, or the real age: the first main goal.
    let start: Int
    /// The first goal not yet reached: the start, then 5 and 10 years below it.
    let main: Int
    /// Every goal in the sequence is reached.
    let allReached: Bool
    /// The first main goal is reached: the plan is in Keep.
    let startReached: Bool
    /// 5 years below the current cardio age, shown only while it is above the main goal.
    let next: Int?

    init(cardioAge: Double, realAge: Int, chosen: Int?) {
        let current = min(Self.top, max(Self.bottom, Int(cardioAge.rounded())))
        let start = Self.clamped(chosen ?? realAge)
        var sequence: [Int] = []
        for offset in [0, Self.step, 2 * Self.step] where !sequence.contains(Self.clamped(start - offset)) {
            sequence.append(Self.clamped(start - offset))
        }
        let open = sequence.first { current > $0 }
        self.current = current
        self.start = start
        main = open ?? sequence.last ?? start
        allReached = open == nil
        startReached = current <= start
        let step = max(Self.bottom, current - Self.step)
        next = current > Self.bottom && (allReached || step > main) ? step : nil
    }

    static func clamped(_ age: Int) -> Int { min(top, max(bottom, age)) }
}

/// Compares each guided fitness check with the previous check of the same method.
struct FitnessCheckReview: Equatable {
    enum Outcome: Equatable { case first, better, same, worse }
    let date: Date
    let kind: FieldTestKind
    let outcome: Outcome
    /// VO2 max change from the previous check of the same method (ml/kg/min).
    let change: Double
    let previousCardioAge: Double?
    let cardioAge: Double
    /// Planned sessions between the two checks, and how many were finished.
    let planned: Int
    let finished: Int
    let hadBreak: Bool
    var mostFinished: Bool { planned == 0 || Double(finished) >= (Double(planned) * 2 / 3).rounded(.up) }
}

enum FitnessChecks {
    /// Changes inside this margin count as about the same: typical day-to-day variation
    /// (finish heart rate about ±4 bpm, mile time about ±20 s, Cooper distance about ±3%)
    /// carried through each published equation. An EleRun choice, not a published threshold.
    static func margin(_ kind: FieldTestKind) -> Double {
        switch kind {
        case .rockport: 1.5 // 0.16 per bpm, 3.26 per minute (Kline 1987)
        case .byuJog: 1.0   // 0.19 per bpm, 1.44 per minute (George 1993)
        case .cooper: 1.5   // about 70 m (0.04 mi) at 1 per 0.0278 mi (Cooper 1968)
        }
    }

    /// The prompt for the next check, in weeks after the latest one.
    static let checkWeeks = 5
    /// After a lower result with missed sessions or a break: recheck after this many weeks.
    static let recheckWeeks = 2

    /// Every guided check in date order, each compared with the previous check of its method.
    static func reviews(_ state: SavedState, until date: Date = .now) -> [FitnessCheckReview] {
        let sex = state.profile.referenceSex
        let checks = state.fitnessResults.filter { $0.isReliable && $0.fieldTest != nil && $0.date <= date }
            .sorted { $0.date < $1.date }
        let runDays = Set(state.profile.runDays ?? [2, 4, 6])
        return checks.compactMap { result in
            guard let kind = result.fieldTest?.kind else { return nil }
            let age = FitnessScience.cardioAge(vo2max: result.vo2max, sex: sex)
            guard let previous = checks.last(where: { $0.date < result.date && $0.fieldTest?.kind == kind }) else {
                return FitnessCheckReview(date: result.date, kind: kind, outcome: .first, change: 0, previousCardioAge: nil,
                                          cardioAge: age, planned: 0, finished: 0, hadBreak: false)
            }
            let change = result.vo2max - previous.vo2max
            let outcome: FitnessCheckReview.Outcome = abs(change) < margin(kind) ? .same : change > 0 ? .better : .worse
            let sessions = sessions(state, from: previous.date, to: result.date, runDays: runDays)
            return FitnessCheckReview(date: result.date, kind: kind, outcome: outcome, change: change,
                                      previousCardioAge: FitnessScience.cardioAge(vo2max: previous.vo2max, sex: sex),
                                      cardioAge: age, planned: sessions.planned, finished: sessions.finished,
                                      hadBreak: hadBreak(state, from: previous.date, to: result.date))
        }
    }

    /// Scheduled run days strictly between two checks, and the days with a finished planned session.
    static func sessions(_ state: SavedState, from start: Date, to end: Date, runDays: Set<Int>) -> (planned: Int, finished: Int) {
        let calendar = Calendar.current
        var planned = 0
        var day = calendar.startOfDay(for: start)
        let last = calendar.startOfDay(for: end)
        while let next = calendar.date(byAdding: .day, value: 1, to: day), next < last {
            day = next
            if runDays.contains(calendar.component(.weekday, from: day)) { planned += 1 }
        }
        let finished = Set(state.workouts.filter {
            $0.date > start && $0.date < end && $0.training?.plan != nil && TrainingHistory.isFinished($0)
        }.map { calendar.startOfDay(for: $0.date) }).count
        return (planned, min(planned, finished))
    }

    /// A week or more without any workout between two checks.
    static func hadBreak(_ state: SavedState, from start: Date, to end: Date) -> Bool {
        let dates = [start] + state.workouts.map(\.date).filter { $0 > start && $0 < end }.sorted() + [end]
        return zip(dates, dates.dropFirst()).contains {
            $1.timeIntervalSince($0) >= Double(TrainingHistory.breakDays) * 86_400
        }
    }

    /// About the same twice in a row, with most planned sessions finished both times, both
    /// checks on or after `since` (when Raise began): the period between them was all Raise
    /// or Keep, so one weekly interval session had a full check period before a second.
    static func plateau(_ reviews: [FitnessCheckReview], since: Date?) -> Bool {
        guard let since else { return false }
        return zip(reviews, reviews.dropFirst()).contains { earlier, later in
            earlier.outcome == .same && later.outcome == .same && earlier.mostFinished && later.mostFinished
                && earlier.date >= since
        }
    }

    /// When the next check is due: 5 weeks after the latest result, or 2 weeks after a lower
    /// guided result when sessions were missed or there was a break.
    static func nextCheck(latest: FitnessResult?, reviews: [FitnessCheckReview]) -> Date? {
        guard let latest else { return nil }
        let calendar = Calendar.current
        if let review = reviews.last, review.date == latest.date, review.outcome == .worse,
           review.hadBreak || !review.mostFinished {
            return calendar.date(byAdding: .weekOfYear, value: recheckWeeks, to: latest.date)
        }
        return calendar.date(byAdding: .weekOfYear, value: checkWeeks, to: latest.date)
    }
}

/// The phase as Today and Plan describe it.
struct CardioOutlook: Equatable {
    var phase: CardioPhase
    var kind: WorkoutKind
    var baseMinutes: Int
    var weekly: Int
    var plateau = false
    var comfortable = true
    var runDays = 3
    var intervalsOff: Bool

    /// Plan header: the phase and what it means this week.
    var summary: String {
        let activity = kind == .walkRun ? "jog" : "walk"
        switch phase {
        case .build: return "Build · until you can \(activity) \(baseMinutes) minutes without stopping"
        case .raise, .keep:
            if intervalsOff { return "\(phase.title) · interval sessions off until you get medical advice" }
            let sessions = weekly == 1 ? "one interval session a week" : "\(weekly) interval sessions a week"
            return phase == .raise ? "Raise · \(sessions)" : "Keep · goal reached, \(sessions)"
        }
    }

    /// Today: one line on how this session lowers cardio age.
    func line(for plan: TrainingPlan) -> String {
        let activity = (plan.configuration?.kind ?? plan.workoutKind) == .walk ? "walking" : "jogging"
        let phase = plan.cardioPhase ?? phase
        if phase == .build { return "Build: regular easy \(activity) lowers cardio age most when you're starting out." }
        if plan.isInterval {
            return phase == .raise ? "Raise: hard intervals lift VO₂max, which lowers cardio age."
                : "Keep: weekly intervals hold your VO₂max while you aim for the next goal."
        }
        if intervalsOff { return "\(phase.title): interval sessions are off until you get medical advice." }
        return "\(phase.title): easy sessions keep your base between interval sessions."
    }
}

/// Phases and interval sessions. Regular sessions keep the walk & jog progression unchanged.
enum CardioPlanner {
    /// A base: one jog (or walk, for Easy walk) this long without stopping, or the whole main
    /// block when the session is shorter.
    static let baseSeconds = 1200.0
    /// Finished sessions at the base before interval sessions start.
    static let sessionsAtBase = 2
    static let effortSeconds = 240.0
    static let shortEffortSeconds = 180.0
    static let recoverySeconds = 180.0
    static let maximumEfforts = 4
    static let minimumEfforts = 2

    struct Phase: Equatable {
        var phase: CardioPhase
        /// Finished sessions at the base in the past 30 days.
        var baseSessions: Int
        /// When the second session at the base was finished (Raise began).
        var raiseStart: Date?
        var threshold: Double
    }

    /// Build until two finished sessions in the past 30 days each held one jog (or walk) of
    /// the base; then Raise, or Keep once the cardio age has reached the first main goal.
    static func phase(_ history: TrainingHistory, kind: WorkoutKind, targetMain: Double, cardio: CardioStatus) -> Phase {
        let threshold = min(baseSeconds, targetMain) - 0.5
        let phaseKind: PhaseKind = kind == .walkRun ? .jog : .walk
        let atBase = history.plans.filter { workout in
            guard let plan = workout.training?.plan, !plan.isInterval, history.completed(workout) else { return false }
            return history.longestPhase(workout, kind: phaseKind) >= threshold
        }
        let windowStart = Calendar.current.date(byAdding: .day, value: -TrainingHistory.capWindowDays, to: history.date) ?? history.date
        let recent = atBase.filter { $0.date >= windowStart }.count
        let chronological = atBase.sorted { $0.date < $1.date }
        let raiseStart = chronological.count >= sessionsAtBase ? chronological[sessionsAtBase - 1].date : nil
        guard recent >= sessionsAtBase else {
            return Phase(phase: .build, baseSessions: recent, raiseStart: raiseStart, threshold: threshold)
        }
        let keep = cardio.goals?.startReached == true
        return Phase(phase: keep ? .keep : .raise, baseSessions: recent, raiseStart: raiseStart, threshold: threshold)
    }

    /// Interval sessions a week: one, or two after fitness checks came out about the same
    /// twice in a row with most sessions finished, while the last two interval sessions
    /// weren't rated Hard or Too much. Never more than the run days minus one.
    static func weeklyIntervals(_ state: SavedState, history: TrainingHistory, phase: Phase) -> Int {
        weekly(state, history: history, phase: phase).count
    }

    struct Weekly: Equatable {
        var count: Int
        /// Two checks in a row about the same, with most planned sessions finished, in Raise or Keep.
        var plateau: Bool
        /// The last two interval sessions weren't rated Hard or Too much.
        var comfortable: Bool
        var runDays: Int
    }

    static func weekly(_ state: SavedState, history: TrainingHistory, phase: Phase) -> Weekly {
        let runDays = Set(state.profile.runDays ?? [2, 4, 6]).count
        let reviews = FitnessChecks.reviews(state, until: history.date)
        let recentIntervals = intervalSessions(history).prefix(2)
        let comfortable = recentIntervals.allSatisfy {
            $0.training?.feeling != .hard && $0.training?.feeling != .tooMuch
        }
        let plateau = phase.phase != .build && FitnessChecks.plateau(reviews, since: phase.raiseStart)
        guard phase.phase != .build else { return Weekly(count: 0, plateau: false, comfortable: comfortable, runDays: runDays) }
        let target = plateau && comfortable ? 2 : 1
        return Weekly(count: min(target, max(1, runDays - 1)), plateau: plateau, comfortable: comfortable, runDays: runDays)
    }

    /// Saved interval sessions of any type, newest first.
    static func intervalSessions(_ history: TrainingHistory) -> [WorkoutRecord] {
        history.workouts.filter { $0.training?.plan?.isInterval == true }
    }

    /// Whether the requested day's session is an interval session. Only scheduled run days
    /// qualify, never the day after (or the day of) another interval session, at most the
    /// weekly number (Monday to Sunday). With one a week, the session before it is a regular
    /// one. Previews of later days this week assume the earlier scheduled days happen as
    /// planned, never that they were finished.
    static func isIntervalDay(_ requested: Date, now: Date, runDays: Set<Int>, weekly: Int,
                              history: TrainingHistory, savedToday: Bool) -> Bool {
        guard weekly > 0 else { return false }
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        let day = calendar.startOfDay(for: max(requested, now))
        let intervals = intervalSessions(history)
        func saved(in week: DateInterval) -> Int { intervals.filter { week.contains($0.date) && $0.date <= now }.count }
        var week = mondayWeek(containing: today, calendar: calendar)
        var count = saved(in: week)
        var lastInterval = intervals.first.map { calendar.startOfDay(for: $0.date) }
        var previousWasInterval = history.workouts.first { $0.training?.plan != nil }?.training?.plan?.isInterval ?? false
        var candidate = today
        while candidate <= day {
            if !week.contains(candidate) {
                week = mondayWeek(containing: candidate, calendar: calendar)
                count = saved(in: week)
            }
            let scheduled = runDays.contains(calendar.component(.weekday, from: candidate))
            let skip = candidate == today && savedToday
            if scheduled && !skip {
                let spaced = lastInterval.map { (calendar.dateComponents([.day], from: $0, to: candidate).day ?? 0) >= 2 } ?? true
                let eligible = count < weekly && spaced && (weekly > 1 || !previousWasInterval)
                if candidate == day { return eligible }
                if eligible {
                    count += 1
                    lastInterval = candidate
                }
                previousWasInterval = eligible
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: candidate) else { break }
            candidate = next
        }
        return false
    }

    static func mondayWeek(containing date: Date, calendar: Calendar) -> DateInterval {
        let day = calendar.startOfDay(for: date)
        let sinceMonday = (calendar.component(.weekday, from: day) + 5) % 7
        let monday = calendar.date(byAdding: .day, value: -sinceMonday, to: day) ?? day
        let next = calendar.date(byAdding: .day, value: 7, to: monday) ?? monday.addingTimeInterval(7 * 86_400)
        return DateInterval(start: monday, end: next)
    }

    /// NTNU 4×4 (Helgerud 2007): 4-minute hard efforts with 3-minute easy recoveries between
    /// them, as many as fit up to four and at least two; 3-minute efforts when two 4-minute
    /// ones don't fit. For Walk & jog, all of it is jogging and stays within `jogCap` (the
    /// 10% rule). Easy walk uses brisk or uphill walking efforts. Walking left over comes
    /// before the cool-down. Nil when not even two short efforts fit.
    static func intervalPhases(kind: WorkoutKind, main: Double, jogCap: Double?) -> [WorkoutPhase]? {
        for effort in [effortSeconds, shortEffortSeconds] {
            var efforts = min(maximumEfforts, Int((main + recoverySeconds) / (effort + recoverySeconds)))
            if kind == .walkRun, let jogCap {
                while efforts >= minimumEfforts,
                      Double(efforts) * effort + Double(efforts - 1) * recoverySeconds > jogCap { efforts -= 1 }
            }
            guard efforts >= minimumEfforts else { continue }
            return layout(kind: kind, main: main, efforts: efforts, effort: effort)
        }
        return nil
    }

    private static func layout(kind: WorkoutKind, main: Double, efforts: Int, effort: Double) -> [WorkoutPhase] {
        let jogging = kind == .walkRun
        var phases = [WorkoutPhase(id: 0, title: "Warm up", seconds: 300,
                                   cue: "Walk gently. Let your breathing find its rhythm.", kind: .warmUp)]
        func add(_ title: String, _ seconds: Double, _ cue: String, _ kind: PhaseKind, hard: Bool = false) {
            guard seconds > 0 else { return }
            phases.append(WorkoutPhase(id: phases.count, title: title, seconds: seconds, cue: cue, kind: kind,
                                       intensity: hard ? .hard : nil))
        }
        for index in 0..<efforts {
            if jogging {
                add("Hard effort", effort, "Breathe hard, only a few words at a time.", .jog, hard: true)
            } else {
                add("Brisk walk", effort, "Walk fast or uphill. Breathe hard, only a few words at a time.", .walk, hard: true)
            }
            guard index < efforts - 1 else { break }
            if jogging {
                add("Easy jog", recoverySeconds, "Slow right down. Let your breathing settle.", .jog)
            } else {
                add("Walk", recoverySeconds, "Walk easily. Let your breathing settle.", .walk)
            }
        }
        let used = Double(efforts) * effort + Double(efforts - 1) * recoverySeconds
        let leftover = max(0, main - used)
        var coolDown = 300.0
        if leftover >= TrainingEngine.minimumWalkBreak {
            add("Walk", leftover, "Recover at your own pace. Walking is part of the plan.", .walk)
        } else {
            coolDown += leftover
        }
        add("Cool down", coolDown, "Slow your steps gradually and let your breathing settle.", .coolDown)
        return phases
    }
}
