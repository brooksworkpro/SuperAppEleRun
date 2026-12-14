#if DEBUG
import Foundation

/// Explicit, in-memory checks of Walk & jog progression. Never run at startup and never
/// touch the saved data. New profiles at every starting level and at 20, 30, 45 and 60-minute
/// sessions finish three sessions a week, rated Just right. The first session jogs no more
/// than the matching NHS Couch to 5K session. Every planned session must use the whole chosen
/// time, put Couch to 5K walks between jogs (shortened evenly, never below a minute, only when
/// the session is too short) and leftover walking at the end, and jog no more than 10% above
/// the most jogging in one finished session in the past 30 days. No single jog may be longer
/// than 1.5 times the longest single jog finished in the past 30 days; past that, jogging is
/// split by 1-minute walks. Sessions fall on the profile's run days, so interval sessions
/// (CardioPlanChecks) take one session a week once the base is reached; the progression rules
/// compare regular sessions only.
@MainActor
enum TrainingRegressionChecks {
    struct Result {
        let level: JogLevel
        let minutes: Int
        /// The week (1 = first) of the first session that is one continuous jog filling the
        /// time between warm-up and cool-down.
        let continuousWeek: Int
        let continuousSession: Int
        let firstSession: String
        let firstJog: Double
    }

    /// Long enough for the slowest case to reach one continuous jog.
    static let weeks = 30
    static let lengths = [20, 30, 45, 60]

    /// Jogging in the matching NHS Couch to 5K session, written out apart from JogLevel:
    /// week 1 (8 × 60 s), week 2 (6 × 90 s), week 5 run 1 (3 × 5 min), week 6 run 2
    /// (2 × 10 min) and week 5 run 3 (20 minutes).
    static let couchTo5K: [JogLevel: Double] = [.notYet: 8 * 60, .oneToTwoMinutes: 6 * 90,
                                                .fiveMinutes: 3 * 300, .tenMinutes: 2 * 600,
                                                .twentyMinutes: 20 * 60]
    /// Length of each jog in those sessions; 20 minutes or more is one continuous jog.
    static let couchTo5KJog: [JogLevel: Double] = [.notYet: 60, .oneToTwoMinutes: 90, .fiveMinutes: 300, .tenMinutes: 600]

    /// Couch to 5K walk after a jog: 90 s after jogs under 90 s, 2 min after jogs from 90 s
    /// up to 5 min, 3 min after jogs of 5 min or more.
    static func couchTo5KWalk(after jog: Double) -> Double {
        if jog < 90 { return 90 }
        return jog < 300 ? 120 : 180
    }

    @discardableResult
    static func run(now: Date = .now) -> [Result] {
        var results: [Result] = []
        for minutes in lengths {
            for level in JogLevel.allCases {
                results.append(progression(level: level, minutes: minutes, now: now))
            }
        }
        for minutes in lengths {
            let starts = results.filter { $0.minutes == minutes }.map(\.firstJog)
            precondition(zip(starts, starts.dropFirst()).allSatisfy { $0 <= $1 },
                         "A higher answer never starts with less jogging (\(minutes) min)")
        }
        restartUsesTheStartingLimit(now: now)
        existingJournalKeepsPlan(now: now)
        easingRulesStillApply(now: now)
        longJogStepIsSplit(now: now)
        savedDataStaysCompatible()
        return results
    }

    static func table(_ results: [Result]) -> String {
        var lines = ["Starting level | " + lengths.map { "\($0) min" }.joined(separator: " | ")]
        for level in JogLevel.allCases {
            let cells = lengths.map { minutes in
                results.first { $0.level == level && $0.minutes == minutes }.map {
                    "week \($0.continuousWeek) (session \($0.continuousSession))"
                } ?? "—"
            }
            lines.append("\(level.title) | " + cells.joined(separator: " | "))
        }
        return lines.joined(separator: "\n")
    }

    private static func progression(level: JogLevel, minutes: Int, now: Date) -> Result {
        let calendar = Calendar.current
        // The whole run lies in the past: the engine never plans beyond today. It starts on a
        // Sunday, so sessions fall on the Monday, Wednesday and Friday run days.
        let day = calendar.startOfDay(for: now.addingTimeInterval(-Double(weeks * 7 + 7) * 86_400))
        let start = calendar.date(byAdding: .day, value: 1 - calendar.component(.weekday, from: day), to: day) ?? day
        var state = profile(minutes: minutes)
        state.preferences?.startingJog = StartingJog(level: level, setAt: start)
        let target = Double(minutes * 60 - 600)
        var continuous: (week: Int, session: Int)?
        var first = "", firstJog = 0.0
        var previous: TrainingPlan?
        var previousLimit: Double?
        for session in 0..<(weeks * 3) {
            let week = session / 3
            let date = start.addingTimeInterval(Double(week * 7 + [1, 3, 5][session % 3]) * 86_400 + 12 * 3600)
            let plan = TrainingEngine.plan(state: state, at: date, kind: .walkRun)
            let main = Array(plan.phases.dropFirst().dropLast())
            let label = "\(level.title), \(minutes) min, session \(session + 1)"
            precondition(abs(plan.totalSeconds - Double(minutes * 60)) < 0.5, "Whole chosen time: \(label)")
            if plan.isInterval {
                // Checked in CardioPlanChecks; here only the 10% guide, then the next regular
                // session must carry on from the previous one.
                let windowStart = calendar.date(byAdding: .day, value: -TrainingHistory.capWindowDays, to: date) ?? date
                let most = state.workouts.filter { $0.date >= windowStart && $0.date < date }
                    .compactMap { $0.training?.plan?.jogSeconds }.max() ?? 0
                precondition(session > 0 && plan.jogSeconds <= most * TrainingEngine.sessionCeiling + 1e-6, "Interval cap: \(label)")
                state.workouts.append(finished(plan, at: date, feeling: .justRight))
                continue
            }
            precondition(plan.progressionRules == TrainingEngine.progressionRules, "Rules version: \(label)")
            precondition(main.contains { $0.resolvedKind == .jog }, "Walk & jog jogs: \(label)")
            precondition(main.filter { $0.resolvedKind == .walk }.allSatisfy { $0.seconds >= TrainingEngine.minimumWalkBreak },
                         "Walk breaks of at least a minute: \(label)")
            precondition(main.filter { $0.resolvedKind == .jog }.count <= TrainingEngine.maximumBlocks, "At most 8 jogs: \(label)")
            let limit = longestLimit(state, before: date)
            if let limit {
                precondition(main.filter { $0.resolvedKind == .jog }.allSatisfy { $0.seconds <= limit + 1e-6 },
                             "No jog over 1.5 times the longest recent jog: \(label)")
            }
            // A repeated session keeps the shape it was planned with.
            let repeated = plan.phases == previous?.phases && plan.adjustment == .hold
            checkWalks(plan, limit: repeated ? previousLimit : limit, label: label)
            if !repeated { previousLimit = limit }
            let windowStart = calendar.date(byAdding: .day, value: -TrainingHistory.capWindowDays, to: date) ?? date
            let most = state.workouts.filter { $0.date >= windowStart && $0.date < date }
                .compactMap { $0.training?.plan?.jogSeconds }.max()
            if let most {
                precondition(plan.jogSeconds <= most * TrainingEngine.sessionCeiling + 1e-6,
                             "Jogging \(plan.jogSeconds) s over 110% of \(most) s: \(label)")
            } else {
                precondition(session == 0, "Only the first session has no reference: \(label)")
            }
            if session == 0 {
                first = TodayPhaseSummary.text(plan.phases)
                firstJog = plan.jogSeconds
                precondition(plan.adjustment == .starting, "Starts at the level: \(label)")
                precondition(plan.jogSeconds <= couchTo5K[level, default: 0], "No more than the Couch to 5K session: \(label)")
                checkStart(plan, level: level, main: target, label: label)
            }
            if let previous {
                // Every session is finished and rated Just right: jogging never drops, and a
                // step adds jogging or, held by the longest-jog rule, lengthens the longest jog.
                let longest: (TrainingPlan) -> Double = { $0.phases.filter { $0.resolvedKind == .jog }.map(\.seconds).max() ?? 0 }
                precondition(plan.jogSeconds >= previous.jogSeconds, "Jogging never drops: \(label)")
                precondition(plan.adjustment != .increase || plan.jogSeconds > previous.jogSeconds
                             || (longest(plan) > longest(previous) && plan.reason == "Longer jogs based on recent workouts."),
                             "A step adds jogging or lengthens the jogs: \(label)")
            }
            previous = plan
            if continuous == nil, main.count == 1, main[0].resolvedKind == .jog {
                continuous = (week + 1, session + 1)
            }
            state.workouts.append(finished(plan, at: date, feeling: .justRight))
        }
        guard let continuous else { preconditionFailure("\(level.title), \(minutes) min never reached one continuous jog") }
        return Result(level: level, minutes: minutes, continuousWeek: continuous.week,
                      continuousSession: continuous.session, firstSession: first, firstJog: firstJog)
    }

    /// The starting rule, stated separately from the engine: all of the answer's Couch to 5K
    /// jogs when they fit with walks of at least a minute between them (its walks, shortened
    /// evenly to whole five seconds when they don't fit); a session too short even for that
    /// gets as many jogs as fit with full Couch to 5K walks. The answer, or a lower one, with
    /// the most jogging. A pattern too long for the session, or 20 minutes or more, is one jog.
    private static func expectedStart(_ level: JogLevel, main: Double) -> (jog: Double, walk: Double, blocks: Int) {
        var best: (jog: Double, walk: Double, blocks: Int) = (0, 0, 0)
        for candidate in JogLevel.allCases {
            let limit = couchTo5K[candidate, default: 0]
            var option = (jog: min(main, limit), walk: 0.0, blocks: 1)
            if let jog = couchTo5KJog[candidate], jog + 60 <= main {
                let walk = couchTo5KWalk(after: jog)
                var blocks = Int(limit / jog)
                if Double(blocks) * jog + Double(blocks - 1) * 60 <= main {
                    let room = floor((main - Double(blocks) * jog) / Double(max(1, blocks - 1)) / 5) * 5
                    option = (jog, blocks > 1 ? min(walk, room) : 0, blocks)
                } else {
                    blocks = 1
                    while Double(blocks + 1) * jog + Double(blocks) * walk <= main { blocks += 1 }
                    option = (jog, walk, blocks)
                }
            }
            if option.jog * Double(option.blocks) >= best.jog * Double(best.blocks) { best = option }
            if candidate == level { break }
        }
        return best
    }

    /// The first session matches the expected start: its jogs and walks between them, then
    /// the walking left over before the cool-down (under a minute joins the cool-down).
    private static func checkStart(_ plan: TrainingPlan, level: JogLevel, main target: Double, label: String) {
        let main = Array(plan.phases.dropFirst().dropLast())
        let jogs = main.filter { $0.resolvedKind == .jog }
        let start = expectedStart(level, main: target)
        precondition(jogs.count == start.blocks && jogs.allSatisfy { $0.seconds == start.jog }, "Level pattern: \(label)")
        let between = main.indices.filter { main[$0].resolvedKind == .walk && $0 + 1 < main.count }.map { main[$0].seconds }
        precondition(between.allSatisfy { $0 == start.walk }, "Couch to 5K walks between jogs: \(label)")
        let left = target - Double(start.blocks) * start.jog - Double(start.blocks - 1) * start.walk
        let trailing = main.last?.resolvedKind == .walk ? main.last?.seconds ?? 0 : 0
        let coolDown = plan.phases.last?.seconds ?? 0
        precondition(left >= 60 ? trailing == left && coolDown == 300 : trailing == 0 && coolDown == 300 + left,
                     "Walking left over at the end: \(label)")
    }

    /// 1.5 times the longest single jog in one session finished in the past 30 days (every
    /// simulated session is finished in full). Nil when there is none.
    private static func longestLimit(_ state: SavedState, before date: Date) -> Double? {
        let windowStart = Calendar.current.date(byAdding: .day, value: -TrainingHistory.capWindowDays, to: date) ?? date
        let longest = state.workouts.filter { $0.date >= windowStart && $0.date < date }
            .flatMap { $0.training?.plan?.phases ?? [] }.filter { $0.resolvedKind == .jog }.map(\.seconds).max()
        return longest.map { $0 * 1.5 }
    }

    /// Every session: a jog first, then (walk, jog) pairs, then at most one walk at the end.
    /// No jog is longer than `limit`. Walks between jogs are the Couch to 5K walk for the jog
    /// before them, or, when the session is too short for those, one shorter walk (at least a
    /// minute) repeated evenly with nothing left over. Or, only when the jogging is longer
    /// than `limit`, jogs as long as allowed (whole five seconds) split by 1-minute walks, the
    /// rest jogged last: at least a minute and no longer than the others (those shorten only
    /// so the last gets its minute). Walking under a minute left over joins the cool-down.
    private static func checkWalks(_ plan: TrainingPlan, limit: Double?, label: String) {
        let main = Array(plan.phases.dropFirst().dropLast())
        let jogs = main.filter { $0.resolvedKind == .jog }.map(\.seconds)
        if let limit {
            precondition(jogs.allSatisfy { $0 <= limit + 1e-6 },
                         "Longest jog \(jogs.max() ?? 0) s over 1.5 times the longest recent jog: \(label)")
        }
        let coolDown = plan.phases.last?.seconds ?? 0
        precondition(main.first?.resolvedKind == .jog && main.allSatisfy { $0.resolvedKind == .jog || $0.resolvedKind == .walk },
                     "Jogs and walks between warm-up and cool-down: \(label)")
        var between: [(jog: Double, walk: Double)] = []
        var trailing: Double?
        for index in main.indices where main[index].resolvedKind == .walk {
            precondition(main[index - 1].resolvedKind == .jog, "Each walk follows a jog: \(label)")
            if index + 1 < main.count { between.append((main[index - 1].seconds, main[index].seconds)) }
            else { trailing = main[index].seconds }
        }
        precondition(trailing.map { $0 >= 60 } ?? true, "Leftover walk of at least a minute: \(label)")
        precondition(coolDown >= 300 && coolDown < 360, "Under a minute left over joins the cool-down: \(label)")
        guard let walk = between.first?.walk else { return }
        precondition(between.allSatisfy { $0.walk == walk }, "Even walks between jogs: \(label)")
        if let limit, let long = jogs.first, let last = jogs.last, plan.jogSeconds > limit, walk == 60,
           jogs.dropLast().allSatisfy({ $0 == long }), last < long {
            precondition(last >= 60 && (long > limit - 5 || last < 60 + 5 * Double(jogs.count - 1)),
                         "Split into jogs as long as allowed, the rest last: \(label)")
            return
        }
        let full = between.allSatisfy { $0.walk == couchTo5KWalk(after: $0.jog) }
        let walking = between.reduce(0) { $0 + $1.walk } + (trailing ?? 0) + coolDown - 300
        let shortened = walk >= 60 && trailing == nil && between.allSatisfy { walk < couchTo5KWalk(after: $0.jog) }
            && between.reduce(0) { $0 + couchTo5KWalk(after: $1.jog) } > walking
        precondition(full || shortened, "Couch to 5K walks between jogs, shortened only when they don't fit: \(label)")
    }

    /// Changing the answer in Workout settings starts Walk & jog again at that answer's
    /// Couch to 5K session, whatever the person jogged before.
    private static func restartUsesTheStartingLimit(now: Date) {
        let start = Calendar.current.startOfDay(for: now.addingTimeInterval(-70 * 86_400))
        for minutes in lengths {
            var state = profile(minutes: minutes)
            state.preferences?.startingJog = StartingJog(level: .twentyMinutes, setAt: start)
            for day in stride(from: 0, to: 70, by: 2) {
                let date = start.addingTimeInterval(Double(day) * 86_400 + 12 * 3600)
                state.workouts.append(finished(TrainingEngine.plan(state: state, at: date, kind: .walkRun), at: date, feeling: .justRight))
            }
            let before = TrainingEngine.plan(state: state, at: now, kind: .walkRun)
            precondition(before.adjustment != .starting, "The earlier start is behind them (\(minutes) min)")
            for level in JogLevel.allCases {
                state.preferences?.startingJog = StartingJog(level: level, setAt: now.addingTimeInterval(-60))
                let plan = TrainingEngine.plan(state: state, at: now, kind: .walkRun)
                let label = "Restart at \(level.title), \(minutes) min"
                precondition(plan.adjustment == .starting && plan.jogSeconds <= couchTo5K[level, default: 0], label)
                checkStart(plan, level: level, main: Double(minutes * 60 - 600), label: label)
            }
        }
    }

    /// A profile saved by an earlier EleRun: no starting level, plans without a rules version.
    /// Its current session stays exactly as saved; jogging steps up after two finished sessions.
    private static func existingJournalKeepsPlan(now: Date) {
        let calendar = Calendar.current
        var state = profile(minutes: 25)
        state.preferences?.startingJog = nil
        state.preferences?.preferredWorkout = nil
        // The old introduction's 20-minute session under a 25-minute setting: 4 × (1 min jog, 1½ min walk).
        var saved = TrainingPlan(stage: 1, title: "Walk & jog", reason: "Repeat your current session.",
                                 phases: [WorkoutPhase(id: 0, title: "Warm up", seconds: 300, cue: "", kind: .warmUp)],
                                 configuration: TrainingConfiguration(kind: .walkRun, minutes: 25, days: [2, 4, 6]),
                                 adjustment: .hold)
        for round in 0..<4 {
            saved.phases.append(WorkoutPhase(id: 1 + round * 2, title: "Easy jog", seconds: 60, cue: "", kind: .jog))
            saved.phases.append(WorkoutPhase(id: 2 + round * 2, title: "Walk", seconds: 90, cue: "", kind: .walk))
        }
        saved.phases.append(WorkoutPhase(id: 9, title: "Cool down", seconds: 300, cue: "", kind: .coolDown))
        let today = calendar.startOfDay(for: now)
        for offset in stride(from: 20, through: 2, by: -2) {
            let date = today.addingTimeInterval(-Double(offset) * 86_400 + 12 * 3600)
            state.workouts.append(finished(saved, at: date, feeling: .justRight))
        }
        for kind in [nil, WorkoutKind.walkRun] {
            let plan = TrainingEngine.plan(state: state, at: now, kind: kind)
            precondition(plan.phases == saved.phases && plan.adjustment == .hold, "An existing profile keeps its current session")
        }
        // Two finished sessions under the new rules, then the next one adds jogging.
        for step in 1...3 {
            let date = now.addingTimeInterval(-Double(3 - step) * 3600 - 1800)
            let plan = TrainingEngine.plan(state: state, at: date, kind: .walkRun)
            if step < 3 {
                precondition(plan.phases == saved.phases, "Same session until two are finished")
                state.workouts.append(finished(plan, at: date, feeling: .comfortable))
            } else {
                precondition(plan.adjustment == .increase && plan.jogSeconds > saved.jogSeconds
                             && plan.jogSeconds <= saved.jogSeconds * TrainingEngine.sessionCeiling, "Then up to 10% more jogging")
                checkWalks(plan, limit: longestLimit(state, before: date), label: "Existing profile's first step")
            }
        }
    }

    /// Hard repeats the session, Too much eases one session only, and a break steps back.
    private static func easingRulesStillApply(now: Date) {
        let start = Calendar.current.startOfDay(for: now.addingTimeInterval(-30 * 86_400))
        var state = profile(minutes: 30)
        state.preferences?.startingJog = StartingJog(level: .notYet, setAt: start)
        func next(_ day: Int) -> TrainingPlan {
            TrainingEngine.plan(state: state, at: start.addingTimeInterval(Double(day) * 86_400 + 12 * 3600), kind: .walkRun)
        }
        func finish(_ plan: TrainingPlan, _ day: Int, _ feeling: WorkoutFeeling?) {
            var record = finished(plan, at: start.addingTimeInterval(Double(day) * 86_400 + 12 * 3600), feeling: .justRight)
            record.training?.feeling = feeling
            state.workouts.append(record)
        }
        let base = next(0)
        finish(base, 0, nil) // A missing rating counts as Just right.
        finish(next(2), 2, .justRight)
        let increased = next(4)
        precondition(increased.adjustment == .increase && increased.jogSeconds > base.jogSeconds, "Two finished sessions add jogging")
        finish(increased, 4, .hard)
        let afterHard = next(6)
        precondition(afterHard.adjustment == .hold && afterHard.phases == increased.phases, "Hard repeats the session")
        finish(afterHard, 6, .tooMuch)
        let eased = next(8)
        precondition(eased.adjustment == .easier && eased.jogSeconds < increased.jogSeconds, "Too much eases the next session")
        checkWalks(eased, limit: longestLimit(state, before: start.addingTimeInterval(8 * 86_400 + 12 * 3600)), label: "Eased session")
        finish(eased, 8, .justRight)
        let afterEased = next(10)
        precondition(afterEased.phases == increased.phases, "An eased session is a one-off")
        let returning = next(20)
        precondition(returning.adjustment == .returning && returning.jogSeconds < increased.jogSeconds
                     && returning.jogSeconds >= base.jogSeconds, "A break steps back, never below the start")
        checkWalks(returning, limit: longestLimit(state, before: start.addingTimeInterval(20 * 86_400 + 12 * 3600)),
                   label: "Session after a break")
    }

    /// The step that would turn 2 × 16:55 jogs (a 70-second walk between) in a 45-minute
    /// session into 35 minutes nonstop is split instead: 25:20 (1.5 times 16:55, whole five
    /// seconds), a 1-minute walk, then 8:40. Two finished sessions later, 35 minutes nonstop.
    private static func longJogStepIsSplit(now: Date) {
        var state = profile(minutes: 45)
        state.preferences?.startingJog = StartingJog(level: .fiveMinutes, setAt: now.addingTimeInterval(-20 * 86_400))
        // Regular progression only: on a run day the 25-minute jogs would reach the interval base.
        state.preferences?.intervalScreening = IntervalScreening(date: now, medical: true)
        var saved = TrainingPlan(stage: 1, title: "Walk & jog", reason: "", phases: [],
                                 configuration: TrainingConfiguration(kind: .walkRun, minutes: 45, days: [2, 4, 6]),
                                 adjustment: .increase, progressionRules: TrainingEngine.progressionRules)
        saved.phases = [WorkoutPhase(id: 0, title: "Warm up", seconds: 300, cue: "", kind: .warmUp),
                        WorkoutPhase(id: 1, title: "Easy jog", seconds: 1015, cue: "", kind: .jog),
                        WorkoutPhase(id: 2, title: "Walk", seconds: 70, cue: "", kind: .walk),
                        WorkoutPhase(id: 3, title: "Easy jog", seconds: 1015, cue: "", kind: .jog),
                        WorkoutPhase(id: 4, title: "Cool down", seconds: 300, cue: "", kind: .coolDown)]
        for (day, adjustment) in [(6.0, TrainingAdjustment.increase), (4, .hold)] {
            saved.adjustment = adjustment
            state.workouts.append(finished(saved, at: now.addingTimeInterval(-day * 86_400), feeling: .justRight))
        }
        let pattern: (TrainingPlan) -> [Double] = { $0.phases.dropFirst().dropLast().map(\.seconds) }
        let split = TrainingEngine.plan(state: state, at: now, kind: .walkRun)
        precondition(split.adjustment == .increase && pattern(split) == [1520, 60, 520] && split.phases.last?.seconds == 300,
                     "The step to 35 minutes nonstop is split: \(TodayPhaseSummary.text(split.phases))")
        checkWalks(split, limit: longestLimit(state, before: now), label: "Split step")
        var repeated = split
        for hours in [-50.0, -26] {
            state.workouts.append(finished(repeated, at: now.addingTimeInterval(hours * 3600), feeling: .justRight))
            repeated.adjustment = .hold
        }
        let next = TrainingEngine.plan(state: state, at: now, kind: .walkRun)
        precondition(next.adjustment == .increase && pattern(next) == [2100], "Then one continuous jog")
    }

    private static func savedDataStaysCompatible() {
        let decoder = JSONDecoder(), encoder = JSONEncoder()
        var preferences = RunnerPreferences()
        preferences.startingJog = StartingJog(level: .fiveMinutes, setAt: Date(timeIntervalSinceReferenceDate: 800_000_000))
        guard let data = try? encoder.encode(preferences),
              var object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            preconditionFailure("Preferences encode")
        }
        precondition((try? decoder.decode(RunnerPreferences.self, from: data))?.startingJog == preferences.startingJog,
                     "The starting level saves and reopens")
        object["startingJog"] = nil
        let older = try? JSONSerialization.data(withJSONObject: object)
        let reopened = older.flatMap { try? decoder.decode(RunnerPreferences.self, from: $0) }
        precondition(reopened != nil && reopened?.startingJog == nil, "Preferences saved before the starting level still open")
        let plan = #"{"stage":1,"title":"Walk & jog","reason":"","phases":[]}"#
        let decodedPlan = try? decoder.decode(TrainingPlan.self, from: Data(plan.utf8))
        precondition(decodedPlan != nil && decodedPlan?.progressionRules == nil, "Plans saved before the rules version still open")
    }

    private static func profile(minutes: Int) -> SavedState {
        var profile = RunnerProfile.sample
        profile.runDays = [2, 4, 6]
        profile.sessionMinutes = minutes
        var state = SavedState(profile: profile)
        var preferences = RunnerPreferences()
        preferences.preferredWorkout = .walkRun
        state.preferences = preferences
        return state
    }

    private static func finished(_ plan: TrainingPlan, at date: Date, feeling: WorkoutFeeling) -> WorkoutRecord {
        var record = WorkoutRecord(date: date, title: plan.title, seconds: plan.totalSeconds, effort: .moderate)
        record.endedAt = date.addingTimeInterval(plan.totalSeconds)
        record.training = TrainingFeedback(stage: plan.stage, plannedSeconds: plan.totalSeconds, feeling: feeling, plan: plan)
        return record
    }
}
#endif
