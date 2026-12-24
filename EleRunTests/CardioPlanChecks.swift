import Foundation
import Testing
@testable import EleRun

/// In-memory tests of the cardio-age phases; they never touch saved data. Unfit, average and fit cardio ages with every jogging answer follow 20
/// weeks of Monday, Wednesday and Friday 45-minute sessions, all finished and rated Just
/// right, with a one-mile walk check every 5 weeks that comes out better, about the same or
/// worse (and worse after a two-week break, with a recheck 2 weeks later). The rules are
/// restated here apart from the engine: Build until two finished regular sessions in the past
/// 30 days held one jog of 20 minutes; then Raise, or Keep once the cardio age is at or below
/// the main goal. Interval sessions only from then on, never on back-to-back days, one a week
/// (two after two checks in a row about the same with most sessions finished), within the
/// 10% and 1.5× caps; better and worse checks never change a session.
@MainActor
@Suite("Cardio-age phases")
enum CardioPlanChecks {
    private static let now = Date.now

    enum Fitness: String, CaseIterable {
        case unfit, average, fit
        /// Cardio ages for the 42-year-old sample profile.
        var cardioAge: Double {
            switch self {
            case .unfit: 62
            case .average: 45
            case .fit: 33
            }
        }
    }
    enum Trend: String, CaseIterable {
        case better, same, worse, breakThenWorse = "worse after a break"
        /// VO2 max change at each check (ml/kg/min); the walk test's margin is 1.5.
        var change: Double {
            switch self {
            case .better: 2.5
            case .same: 0.4
            case .worse, .breakThenWorse: -2.5
            }
        }
    }

    static let weeks = 20
    static let minutes = 45
    static let runDays = [2, 4, 6]
    static let main = Double(minutes * 60 - 600)

    struct Case: Sendable, CustomTestStringConvertible {
        let fitness: Fitness
        let level: JogLevel
        let trend: Trend
        var testDescription: String { "\(fitness.rawValue) · \(level.title) · \(trend.rawValue)" }
    }
    nonisolated static let cases = Fitness.allCases.flatMap { fitness in
        JogLevel.allCases.flatMap { level in Trend.allCases.map { Case(fitness: fitness, level: level, trend: $0) } }
    }

    /// Every fitness, answer and trend over 20 weeks; prints the case's timeline.
    @Test(arguments: cases)
    static func twentyWeeks(_ item: Case) throws {
        print(try simulate(fitness: item.fitness, level: item.level, trend: item.trend, now: now).timeline)
    }

    struct Session {
        let date: Date
        let plan: TrainingPlan
        let skipped: Bool
    }

    struct Outcome {
        let sessions: [Session]
        let timeline: String
    }

    // MARK: - The 20-week cases

    static func simulate(fitness: Fitness, level: JogLevel, trend: Trend, now: Date,
                         screening: IntervalScreening? = nil, intervalFeeling: WorkoutFeeling = .justRight) throws -> Outcome {
        let calendar = Calendar.current
        let start = sunday(weeks: weeks + 2, before: now)
        let label = "\(fitness.rawValue) · \(level.title) · \(trend.rawValue)"
        var state = profile(start: start, level: level)
        state.preferences?.intervalScreening = screening
        var vo2 = vo2max(cardioAge: fitness.cardioAge)
        state.fitnessResults.append(check(vo2, at: start.addingTimeInterval(9 * 3600)))
        var checkDays = [34, 69, 104, 139]
        if trend == .breakThenWorse { checkDays = [34, 69, 83, 118] }
        let skipped: Set<Int> = trend == .breakThenWorse ? [5, 6] : []
        var sessions: [Session] = []
        var checkLines: [Int: String] = [:]
        var checks = checkDays
        for week in 0..<weeks {
            for day in [1, 3, 5] {
                let offset = week * 7 + day
                while let next = checks.first, next < offset {
                    checks.removeFirst()
                    let recheck = trend == .breakThenWorse && next == 83
                    vo2 += recheck ? Trend.better.change : trend.change
                    state.fitnessResults.append(check(vo2, at: start.addingTimeInterval(Double(next) * 86_400 + 9 * 3600)))
                    checkLines[next / 7] = checkSummary(state, label: label)
                }
                let date = start.addingTimeInterval(Double(offset) * 86_400 + 12 * 3600)
                let plan = TrainingEngine.plan(state: state, at: date, kind: .walkRun)
                let caseLabel = "\(label), week \(week + 1), day \(day)"
                if skipped.contains(week) {
                    sessions.append(Session(date: date, plan: plan, skipped: true))
                    continue
                }
                try verify(plan, state: state, date: date, label: caseLabel, sessions: sessions, trend: trend)
                sessions.append(Session(date: date, plan: plan, skipped: false))
                state.workouts.append(finished(plan, at: date, feeling: plan.isInterval ? intervalFeeling : .justRight))
            }
        }
        for next in checks {
            vo2 += trend.change
            state.fitnessResults.append(check(vo2, at: start.addingTimeInterval(Double(next) * 86_400 + 9 * 3600)))
            checkLines[next / 7] = checkSummary(state, label: label)
        }
        let lines = timeline(label, sessions: sessions, checks: checkLines)
        // Hard ratings hold the plan and pause interval sessions, so weeks without one are expected.
        verifyPlacement(sessions.filter { !$0.skipped }, state: state, label: lines, calendar: calendar,
                        weeklyExpected: intervalFeeling != .hard && intervalFeeling != .tooMuch)
        if level == .twentyMinutes, screening == nil {
            // "20 minutes or more" reaches the base in its first two sessions.
            #expect(sessions[2].plan.cardioPhase != .build, "Raise after the first two sessions: \(label)")
        }
        return Outcome(sessions: sessions, timeline: lines)
    }

    /// Phase, layout and caps of one planned session, from the rules restated here.
    private static func verify(_ plan: TrainingPlan, state: SavedState, date: Date, label: String,
                               sessions: [Session], trend: Trend) throws {
        #expect(abs(plan.totalSeconds - Double(minutes * 60)) < 0.5, "Whole chosen time: \(label)")
        let expected = expectedPhase(state, at: date)
        #expect(plan.cardioPhase == expected, "Phase \(plan.cardioPhase?.rawValue ?? "none"), expected \(expected): \(label)")
        let window = Calendar.current.date(byAdding: .day, value: -TrainingNumbers.capWindowDays, to: date)!
        let recent = state.workouts.filter { $0.date >= window && $0.date < date }
        if let most = recent.compactMap({ $0.training?.plan?.jogSeconds }).max() {
            #expect(plan.jogSeconds <= most * TrainingNumbers.sessionCeiling + 1e-6, "10% cap: \(label)")
        }
        if let longest = recent.compactMap({ $0.training?.plan.map(longestJog) }).max() {
            #expect(longestJog(plan) <= longest * TrainingNumbers.longestJogCeiling + 1e-6, "1.5× cap: \(label)")
        }
        if plan.isInterval {
            #expect(expected != .build, "No interval session in Build: \(label)")
            let most = recent.compactMap { $0.training?.plan?.jogSeconds }.max() ?? 0
            try checkIntervalLayout(plan, cap: floor(most * TrainingNumbers.sessionCeiling), label: label)
        }
        if trend != .same {
            // Better or worse checks never change a session: the same plan as with only the
            // first check (phase label aside).
            var unchecked = state
            unchecked.fitnessResults = Array(state.fitnessResults.prefix(1))
            let plain = TrainingEngine.plan(state: unchecked, at: date, kind: .walkRun)
            #expect(plain.phases == plan.phases && plain.adjustment == plan.adjustment,
                         "A check result changed the session: \(label)")
        }
    }

    /// 4-minute hard efforts (3-minute when two don't fit) with 3-minute easy jogs between,
    /// 2 to 4 of them within the 10% cap, leftover walking before the cool-down.
    private static func checkIntervalLayout(_ plan: TrainingPlan, cap: Double, label: String) throws {
        var expected: (count: Int, effort: Double)?
        for effort in [240.0, 180.0] {
            var count = 4
            while count >= 2, Double(count) * effort + Double(count - 1) * 180 > min(main, cap) { count -= 1 }
            if count >= 2 { expected = (count, effort); break }
        }
        let layout = try #require(expected, "No interval session fits: \(label)")
        let main = Array(plan.phases.dropFirst().dropLast())
        let efforts = main.filter(\.isHard)
        #expect(efforts.count == layout.count && efforts.allSatisfy { $0.seconds == layout.effort && $0.resolvedKind == .jog },
                     "\(layout.count) × \(Int(layout.effort / 60)) min efforts: \(label) · \(TodayPhaseSummary.text(plan.phases))")
        try #require(main.count >= layout.count * 2 - 1, "Efforts and recoveries: \(label)")
        for index in 0..<(layout.count * 2 - 1) {
            let phase = main[index]
            #expect(index.isMultiple(of: 2) ? phase.isHard
                         : (!phase.isHard && phase.resolvedKind == .jog && phase.seconds == 180),
                         "Efforts alternate with 3-minute easy jogs: \(label)")
        }
        let used = Double(layout.count) * layout.effort + Double(layout.count - 1) * 180
        let leftover = self.main - used
        let rest = main.dropFirst(layout.count * 2 - 1)
        if leftover >= TrainingNumbers.minimumWalkBreak {
            #expect(rest.count == 1 && rest.first?.resolvedKind == .walk && rest.first?.seconds == leftover,
                         "Leftover walking before the cool-down: \(label)")
        } else {
            #expect(rest.isEmpty && plan.phases.last?.seconds == 300 + leftover, "Short leftover joins the cool-down: \(label)")
        }
        #expect(plan.phases.first?.seconds == 300 && plan.phases.first?.resolvedKind == .warmUp, "Warm-up: \(label)")
    }

    /// Never on back-to-back days, at most two a Monday–Sunday week, two only after a plateau,
    /// and at least one in every full week of Raise or Keep without a break or easing.
    private static func verifyPlacement(_ sessions: [Session], state: SavedState, label: String, calendar: Calendar,
                                        weeklyExpected: Bool) {
        let intervals = sessions.filter { $0.plan.isInterval }
        for (earlier, later) in zip(intervals, intervals.dropFirst()) {
            let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: earlier.date),
                                               to: calendar.startOfDay(for: later.date)).day ?? 0
            #expect(days >= 2, "Interval sessions on back-to-back days: \(label)")
        }
        let reviews = FitnessChecks.reviews(state)
        // Every session here is finished: Raise begins with the last Build session.
        let firstRaise = sessions.firstIndex { $0.plan.cardioPhase != .build }
        let raiseBegan = firstRaise.flatMap { $0 > 0 ? sessions[$0 - 1].date : nil } ?? .distantPast
        let weeks = Dictionary(grouping: sessions) { MondayWeek.containing($0.date, calendar: calendar).start }
        for (_, week) in weeks {
            let count = week.filter { $0.plan.isInterval }.count
            #expect(count <= 2, "At most two interval sessions a week: \(label)")
            if count == 2 {
                let first = week.first { $0.plan.isInterval }!
                let plateau = zip(reviews, reviews.dropFirst()).contains {
                    $0.outcome == .same && $1.outcome == .same && $0.mostFinished && $1.mostFinished && $1.date < first.date
                        && $0.date >= raiseBegan
                }
                #expect(plateau, "Two interval sessions a week only after two checks about the same: \(label)")
            }
            let steady = week.count == 3 && week.allSatisfy { $0.plan.cardioPhase != .build }
                && week.allSatisfy { $0.plan.adjustment != .returning && $0.plan.adjustment != .easier }
            if steady && weeklyExpected && state.preferences?.intervalScreening?.concern != true {
                #expect(count >= 1, "An interval session every week in Raise and Keep: \(label)")
            }
        }
    }

    /// Build until two finished regular sessions in the past 30 days each held one jog of the
    /// base (20 minutes, or the whole main block); then Keep at or below the main goal, else Raise.
    private static func expectedPhase(_ state: SavedState, at date: Date) -> CardioPhase {
        let window = Calendar.current.date(byAdding: .day, value: -TrainingNumbers.capWindowDays, to: date)!
        let threshold = min(1200, main) - 0.5
        let base = state.workouts.filter { workout in
            guard workout.date >= window, workout.date < date, let plan = workout.training?.plan,
                  !plan.phases.contains(where: \.isHard) else { return false }
            return longestJog(plan) >= threshold
        }.count
        guard base >= 2 else { return .build }
        let latest = state.fitnessResults.filter { $0.date <= date }.max { $0.date < $1.date }!
        let age = Int(FitnessScience.cardioAge(vo2max: latest.vo2max, sex: state.profile.referenceSex).rounded())
        return max(25, age) <= state.profile.age ? .keep : .raise
    }

    // MARK: - Safety

    @Test static func safetyRulesApply() throws {
        // A readiness concern stops interval sessions for good (until answered again).
        let concern = try simulate(fitness: .unfit, level: .twentyMinutes, trend: .better, now: now,
                               screening: IntervalScreening(date: now, chest: true))
        #expect(!concern.sessions.contains { $0.plan.isInterval }, "A readiness concern stops interval sessions")
        #expect(concern.sessions.contains { $0.plan.cardioPhase == .raise }, "The phase still shows")
        // Unanswered questions don't block: they show before the first interval session.
        let open = try simulate(fitness: .unfit, level: .twentyMinutes, trend: .better, now: now)
        #expect(open.sessions.contains { $0.plan.isInterval }, "Interval sessions start in Raise")
        // Intervals rated Hard never earn a second weekly interval session, even on a plateau.
        let hard = try simulate(fitness: .unfit, level: .twentyMinutes, trend: .same, now: now, intervalFeeling: .hard)
        let calendar = Calendar.current
        let byWeek = Dictionary(grouping: hard.sessions.filter { $0.plan.isInterval }) {
            MondayWeek.containing($0.date, calendar: calendar).start
        }
        #expect(byWeek.values.allSatisfy { $0.count <= 1 }, "Hard-rated intervals keep one a week")
        #expect(!hard.sessions.isEmpty, "Hard case ran")

        // Gates on the day itself, from a profile in Raise on a Monday.
        let start = sunday(weeks: 6, before: now)
        var state = profile(start: start, level: .twentyMinutes)
        state.fitnessResults.append(check(vo2max(cardioAge: 62), at: start))
        for day in [1, 3, 5, 8, 10, 12] {
            let date = start.addingTimeInterval(Double(day) * 86_400 + 12 * 3600)
            state.workouts.append(finished(TrainingEngine.plan(state: state, at: date, kind: .walkRun), at: date, feeling: .justRight))
        }
        let monday = start.addingTimeInterval(15 * 86_400 + 12 * 3600)
        func plan(_ state: SavedState) -> TrainingPlan { TrainingEngine.plan(state: state, at: monday, kind: .walkRun) }
        let baseline = plan(state)
        #expect(baseline.isInterval && baseline.cardioPhase == .raise, "Raise plans Monday's interval session")
        var warning = state
        warning.checkIns.append(checkIn(at: monday.addingTimeInterval(-3600), warning: true))
        #expect(!plan(warning).isInterval && plan(warning).adjustment == .symptoms, "Warning symptoms stop intervals")
        var tired = state
        tired.checkIns.append(checkIn(at: monday.addingTimeInterval(-3600), tired: true))
        #expect(!plan(tired).isInterval && plan(tired).adjustment == .easier, "A tired check-in eases instead")
        for feeling in [WorkoutFeeling.hard, .tooMuch] {
            var rated = state
            rated.workouts[rated.workouts.count - 1].training?.feeling = feeling
            #expect(!plan(rated).isInterval, "\(feeling) on the last session: no interval session next")
        }
        var unfinished = state
        unfinished.workouts[unfinished.workouts.count - 1].seconds = 900
        #expect(!plan(unfinished).isInterval && plan(unfinished).adjustment == .easier, "An unfinished session eases")
        var away = state
        away.workouts.removeAll { $0.date > start.addingTimeInterval(6 * 86_400) }
        let returning = TrainingEngine.plan(state: away, at: monday, kind: .walkRun)
        #expect(!returning.isInterval && returning.adjustment == .returning, "A break steps back without intervals")
        // An interval session rated Hard: the next session is regular, and the 10% cap holds.
        var afterInterval = state
        afterInterval.workouts.append(finished(baseline, at: monday, feeling: .hard))
        let wednesday = monday.addingTimeInterval(2 * 86_400)
        let next = TrainingEngine.plan(state: afterInterval, at: wednesday, kind: .walkRun)
        #expect(!next.isInterval && next.adjustment == .hold, "After a Hard interval session: a regular, repeated session")
        // Even with two a week and every day a run day: never the day after an interval session.
        var daily = state
        daily.workouts.append(finished(baseline, at: monday, feeling: .justRight))
        let config = TrainingConfiguration(kind: .walkRun, minutes: minutes, days: Array(1...7))
        for (offset, allowed) in [(1, false), (2, true)] {
            let date = monday.addingTimeInterval(Double(offset) * 86_400)
            let history = TrainingHistory(state: daily, at: date, configuration: config, calendar: .current)
            #expect(CardioPlanner.isIntervalDay(date, now: date, runDays: Set(1...7), weekly: 2, history: history,
                                                     savedToday: false) == allowed, "Never on back-to-back days (+\(offset))")
        }
    }

    @Test static func walkUsesBriskWalking() throws {
        let start = sunday(weeks: 4, before: now)
        var state = profile(start: start, level: .notYet)
        state.preferences?.preferredWorkout = .walk
        state.profile.sessionMinutes = 30
        state.fitnessResults.append(check(vo2max(cardioAge: 62), at: start))
        var intervals: [TrainingPlan] = []
        for week in 0..<3 {
            var weekly = 0
            for day in [1, 3, 5] {
                let date = start.addingTimeInterval(Double(week * 7 + day) * 86_400 + 12 * 3600)
                let plan = TrainingEngine.plan(state: state, at: date, kind: .walk)
                #expect(!plan.phases.contains { $0.resolvedKind == .jog }, "Easy walk never jogs")
                #expect(plan.isInterval == false || state.workouts.count >= 2, "Raise after two finished walks")
                if plan.isInterval { intervals.append(plan); weekly += 1 }
                state.workouts.append(finished(plan, at: date, feeling: .justRight))
            }
            // Raise begins with the third session, on the first Friday.
            #expect(weekly == 1, "Easy walk: one brisk walking interval session a week (week \(week + 1))")
        }
        let first = try #require(intervals.first, "Easy walk: an interval session")
        let main = Array(first.phases.dropFirst().dropLast())
        #expect(main.prefix(5).map(\.title) == ["Brisk walk", "Walk", "Brisk walk", "Walk", "Brisk walk"]
                     && main.filter(\.isHard).allSatisfy { $0.seconds == 240 },
                     "Brisk or uphill walking efforts: \(TodayPhaseSummary.text(first.phases))")
    }

    // MARK: - Goals and checks

    @Test static func goalsFollowTheRules() {
        func goals(_ age: Double, real: Int = 42, chosen: Int? = nil) -> CardioGoals {
            CardioGoals(cardioAge: age, realAge: real, chosen: chosen)
        }
        var g = goals(62)
        #expect(g.next == 57 && g.main == 42 && !g.startReached, "Unfit: next 57, main goal is the real age")
        g = goals(44.6)
        #expect(g.next == nil && g.main == 42, "Next step hidden when it would pass the main goal")
        g = goals(41)
        #expect(g.startReached && g.main == 37 && g.next == nil, "At goal: aim 5 years below")
        g = goals(33)
        #expect(g.main == 32 && g.next == nil, "Then 10 years below")
        g = goals(30)
        #expect(g.allReached && g.main == 32 && g.next == 25, "All reached: the next step continues")
        g = goals(30, real: 30)
        #expect(g.main == 25 && g.startReached && !g.allReached, "Never below 25")
        g = goals(25, real: 28)
        #expect(g.allReached && g.main == 25 && g.next == nil, "Bottom of the range")
        g = goals(55, chosen: 50)
        #expect(g.main == 50 && g.next == nil, "A chosen goal replaces the real age")
        g = goals(60, chosen: 50)
        #expect(g.main == 50 && g.next == 55, "Next step 5 below the latest cardio age")
    }

    @Test static func checkMarginsAndRecheck() {
        #expect(FitnessChecks.margin(.rockport) == 1.5 && FitnessChecks.margin(.byuJog) == 1.0
                     && FitnessChecks.margin(.cooper) == 1.5, "About-the-same margins")
        let start = sunday(weeks: 12, before: now)
        var state = profile(start: start, level: .twentyMinutes)
        let vo2 = vo2max(cardioAge: 50)
        state.fitnessResults = [check(vo2, at: start), check(vo2 + 1.4, at: start.addingTimeInterval(35 * 86_400))]
        #expect(FitnessChecks.reviews(state).last?.outcome == .same, "Within the margin: about the same")
        state.fitnessResults.append(check(vo2 - 0.2, at: start.addingTimeInterval(70 * 86_400)))
        let review = FitnessChecks.reviews(state).last!
        #expect(review.outcome == .worse && review.hadBreak && !review.mostFinished, "Worse after no sessions")
        let due = FitnessChecks.nextCheck(latest: state.fitnessResults.last, reviews: FitnessChecks.reviews(state))!
        #expect(abs(due.timeIntervalSince(start.addingTimeInterval(84 * 86_400))) < 7200, "Recheck after 2 weeks")
        let text = FitnessCheckMessage.text(review, reviews: FitnessChecks.reviews(state),
                                            outlook: CardioOutlook(phase: .raise, kind: .walkRun, baseMinutes: 20, weekly: 1, intervalsOff: false),
                                            goals: nil)
        #expect(text.contains("break") && text.contains("2 more weeks"), "Worse after a break suggests a recheck")
        // A different method is never compared.
        var mixed = state
        mixed.fitnessResults[1] = cooperLikeOtherMethod(mixed.fitnessResults[1])
        #expect(FitnessChecks.reviews(mixed).filter { $0.outcome == .first }.count == 2, "Same method only")
    }

    /// About the same can still move the shown cardio age several years (the walk test's 1.5
    /// margin spans about 10 years at 35–45 on the female scale): the message names the years
    /// and direction; with no movement it stays as before.
    @Test static func movementWithinTheMarginIsNamed() {
        let start = sunday(weeks: 12, before: now)
        let raise = CardioOutlook(phase: .raise, kind: .walkRun, baseMinutes: 20, weekly: 1, intervalsOff: false)
        let build = CardioOutlook(phase: .build, kind: .walkRun, baseMinutes: 20, weekly: 0, intervalsOff: false)
        func shown(_ age: Double) -> Int { CardioGoals.clamped(Int(age.rounded())) }
        for (age, change) in [(50.0, 1.4), (40.0, 1.4), (50.0, -1.4), (60.0, -0.6)] {
            var state = profile(start: start, level: .twentyMinutes)
            let vo2 = vo2max(cardioAge: age)
            state.fitnessResults = [check(vo2, at: start), check(vo2 + change, at: start.addingTimeInterval(35 * 86_400))]
            let reviews = FitnessChecks.reviews(state)
            let review = reviews.last!
            let years = shown(review.cardioAge) - shown(FitnessScience.cardioAge(vo2max: vo2, sex: .female))
            #expect(review.outcome == .same && years != 0 && FitnessCheckMessage.yearsMoved(review) == years,
                         "Cardio age \(age) \(change): moved \(years) years within the margin")
            let moved = "Your cardio age moved \(abs(years)) \(abs(years) == 1 ? "year" : "years") \(years < 0 ? "younger" : "older"), which is within normal day-to-day variation for this check, so the plan treats it as about the same."
            let text = FitnessCheckMessage.text(review, reviews: reviews, outlook: raise, goals: nil)
            #expect(text == moved, "Moved message: \(text)")
            let building = FitnessCheckMessage.text(review, reviews: reviews, outlook: build, goals: nil)
            #expect(building.hasPrefix(moved + " Build continues"), "Moved message in Build: \(building)")
        }
        var still = profile(start: start, level: .twentyMinutes)
        let vo2 = vo2max(cardioAge: 50)
        still.fitnessResults = [check(vo2, at: start), check(vo2 + 0.05, at: start.addingTimeInterval(35 * 86_400))]
        let reviews = FitnessChecks.reviews(still)
        #expect(FitnessCheckMessage.yearsMoved(reviews.last!) == 0
                     && FitnessCheckMessage.text(reviews.last!, reviews: reviews, outlook: raise, goals: nil)
                        == "About the same as your last one-mile walk check.", "No movement: the message stays as before")
    }

    @Test static func savedDataStaysCompatible() {
        let decoder = JSONDecoder()
        let phase = #"{"id":1,"title":"Easy jog","seconds":60,"cue":"","kind":"jog"}"#
        let decodedPhase = try? decoder.decode(WorkoutPhase.self, from: Data(phase.utf8))
        #expect(decodedPhase != nil && decodedPhase?.intensity == nil, "Phases saved before intervals still open")
        let plan = #"{"stage":1,"title":"Walk & jog","reason":"","phases":[]}"#
        let decodedPlan = try? decoder.decode(TrainingPlan.self, from: Data(plan.utf8))
        #expect(decodedPlan != nil && decodedPlan?.cardioPhase == nil, "Plans saved before phases still open")
        // Preferences saved before goals have neither key.
        let older = try? JSONEncoder().encode(RunnerPreferences())
        #expect(older.map { !String(decoding: $0, as: UTF8.self).contains("cardioGoal") } == true, "No goal key by default")
        let preferences = older.flatMap { try? decoder.decode(RunnerPreferences.self, from: $0) }
        #expect(preferences != nil && preferences?.cardioGoal == nil && preferences?.intervalScreening == nil,
                     "Preferences saved before goals still open")
        var screening = RunnerPreferences()
        screening.intervalScreening = IntervalScreening(date: Date(timeIntervalSinceReferenceDate: 800_000_000), medical: true)
        screening.cardioGoal = 38
        let data = try? JSONEncoder().encode(screening)
        let reopened = data.flatMap { try? decoder.decode(RunnerPreferences.self, from: $0) }
        #expect(reopened?.intervalScreening == screening.intervalScreening && reopened?.cardioGoal == 38
                     && reopened?.intervalScreening?.concern == true, "Goal and answers save and reopen")
    }

    // MARK: - Timeline

    private static func timeline(_ label: String, sessions: [Session], checks: [Int: String]) -> String {
        var lines = [label]
        for week in 0..<weeks {
            let days = sessions[(week * 3)..<(week * 3 + 3)]
            let phases = days.compactMap { $0.skipped ? nil : $0.plan.cardioPhase?.title }
            var phaseText = phases.first ?? "—"
            if let last = phases.last, last != phaseText { phaseText += "→" + last }
            let cells = days.map { session -> String in
                if session.skipped { return "  off" }
                if session.plan.isInterval {
                    let efforts = session.plan.phases.filter(\.isHard)
                    return "I\(efforts.count)×\(Int((efforts.first?.seconds ?? 0) / 60))"
                }
                let jog = Int((session.plan.jogSeconds / 60).rounded())
                let longest = Int((longestJog(session.plan) / 60).rounded())
                return "j\(jog)" + (longest == jog ? "" : "/\(longest)")
            }
            let paddedPhase = phaseText.padding(toLength: 12, withPad: " ", startingAt: 0)
            let paddedCells = cells.map { $0.padding(toLength: 7, withPad: " ", startingAt: 0) }
            let number = week + 1 < 10 ? "0\(week + 1)" : "\(week + 1)"
            var line = "  w\(number) \(paddedPhase) \(paddedCells.joined(separator: " "))"
            if let check = checks[week] { line += "   ✓ " + check }
            lines.append(line)
        }
        return lines.joined(separator: "\n")
    }

    private static func checkSummary(_ state: SavedState, label: String) -> String {
        let reviews = FitnessChecks.reviews(state)
        guard let review = reviews.last else { return "" }
        let age = Int(review.cardioAge.rounded())
        let change = review.change.formatted(.number.precision(.fractionLength(1)).sign(strategy: .always()))
        var text = "check: \(review.outcome) (\(change)) cardio age \(age), \(review.finished)/\(review.planned) sessions"
        if review.hadBreak { text += ", break" }
        if let due = FitnessChecks.nextCheck(latest: state.fitnessResults.last, reviews: reviews) {
            let weeks = Int((due.timeIntervalSince(review.date) / (7 * 86_400)).rounded())
            text += ", next in \(weeks) weeks"
        }
        return text
    }

    // MARK: - Fixtures

    private static func sunday(weeks: Int, before now: Date) -> Date {
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: now.addingTimeInterval(-Double(weeks * 7) * 86_400))
        let weekday = calendar.component(.weekday, from: day)
        return calendar.date(byAdding: .day, value: -(weekday - 1), to: day) ?? day
    }

    private static func profile(start: Date, level: JogLevel) -> SavedState {
        var profile = RunnerProfile.sample
        profile.runDays = runDays
        profile.sessionMinutes = minutes
        profile.ageSetAt = nil
        var state = SavedState(profile: profile)
        var preferences = RunnerPreferences()
        preferences.preferredWorkout = .walkRun
        preferences.startingJog = StartingJog(level: level, setAt: start)
        state.preferences = preferences
        return state
    }

    /// A finished day on Plan keeps the session that was done, not the plan's next step.
    @Test static func aFinishedDayKeepsItsSession() {
        let calendar = Calendar.current
        let noon = calendar.date(bySettingHour: 12, minute: 0, second: 0, of: Date(timeIntervalSince1970: 1_780_000_000))!
        var state = SavedState(profile: .sample)
        #expect(state.finishedPlan(on: noon) == nil)
        let first = TrainingEngine.plan(state: state, at: noon)
        var record = finished(first, at: noon, feeling: .tooMuch)
        state.workouts = [record]
        #expect(state.finishedPlan(on: noon)?.phases == first.phases)
        #expect(TrainingEngine.plan(state: state, at: noon).phases != first.phases, "Too much eases the plan right away")
        #expect(state.finishedPlan(on: noon.addingTimeInterval(86_400)) == nil)
        // Logged by hand: there was no session plan to show.
        record.training = nil
        state.workouts = [record]
        #expect(state.finishedPlan(on: noon) == nil)
    }

    /// The VO2 max with this cardio age for the sample profile (female reference).
    private static func vo2max(cardioAge: Double) -> Double {
        var low = 20.0, high = 60.0
        for _ in 0..<60 {
            let middle = (low + high) / 2
            if FitnessScience.cardioAge(vo2max: middle, sex: .female) > cardioAge { low = middle } else { high = middle }
        }
        return (low + high) / 2
    }

    /// A guided one-mile walk check with this result (the time solves the Rockport equation).
    private static func check(_ vo2: Double, at date: Date) -> FitnessResult {
        let weight = 70.0, pulse = 140, age = RunnerProfile.sample.age
        let minutes = (132.853 - 0.0769 * weight * 2.2046226218 - 0.3877 * Double(age) - 0.1565 * Double(pulse) - vo2) / 3.2649
        let test = FieldTestPerformance(kind: .rockport, age: age, maleStudyGroup: false, weightKG: weight,
                                        elapsedSeconds: minutes * 60, measuredMeters: 1609.344, finishPulse: pulse)
        let estimate = test.estimate!
        return FitnessResult(date: date, vo2max: estimate, source: test.sourceKey, fieldTest: test)
    }

    private static func cooperLikeOtherMethod(_ result: FitnessResult) -> FitnessResult {
        var test = result.fieldTest!
        test.kind = .byuJog
        test.elapsedSeconds = max(test.elapsedSeconds / 2, 600)
        let estimate = test.estimate!
        return FitnessResult(date: result.date, vo2max: estimate, source: test.sourceKey, fieldTest: test)
    }

    private static func checkIn(at date: Date, warning: Bool = false, tired: Bool = false) -> WeeklyCheckIn {
        WeeklyCheckIn(date: date, energy: tired ? 1 : 4, recovery: tired ? "Tired" : "Good", restingHR: 62,
                      warningSymptoms: warning, note: "")
    }

    private static func finished(_ plan: TrainingPlan, at date: Date, feeling: WorkoutFeeling) -> WorkoutRecord {
        var record = WorkoutRecord(date: date, title: plan.title, seconds: plan.totalSeconds, effort: .moderate)
        record.endedAt = date.addingTimeInterval(plan.totalSeconds)
        record.training = TrainingFeedback(stage: plan.stage, plannedSeconds: plan.totalSeconds, feeling: feeling, plan: plan)
        return record
    }

    private static func longestJog(_ plan: TrainingPlan) -> Double {
        plan.phases.filter { $0.resolvedKind == .jog }.map(\.seconds).max() ?? 0
    }
}
