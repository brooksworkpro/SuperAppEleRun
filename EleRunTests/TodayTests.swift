import Foundation
import Testing
@testable import EleRun

/// What Today says: why this session, done today, the week's count, what moves the number and
/// when a due fitness check leads. Fixed dates in a past week, in memory.
@MainActor @Suite enum TodayTests {
    static let calendar = Calendar.current
    /// Monday, November 30, 2026 at 8:00 plus whole days.
    static func day(_ offset: Int, hour: Int = 8) -> Date {
        let monday = calendar.date(from: DateComponents(year: 2026, month: 11, day: 30, hour: hour))!
        return calendar.date(byAdding: .day, value: offset, to: monday)!
    }

    /// Monday, Wednesday, Friday runner with finished planned sessions from `from` up to `until`.
    static func runner(from: Int, until: Int, level: JogLevel = .oneToTwoMinutes, minutes: Int = 30,
                       feeling: WorkoutFeeling? = .justRight) -> SavedState {
        var profile = RunnerProfile(name: "Sam", age: 42, referenceSex: .female, heightCM: 170, weightKG: 70,
                                    waistInches: 33, restingHR: 62, homeElevationM: 0)
        profile.runDays = [2, 4, 6]
        profile.sessionMinutes = minutes
        var state = SavedState(profile: profile)
        var preferences = RunnerPreferences()
        preferences.preferredWorkout = .walkRun
        preferences.startingJog = StartingJog(level: level, setAt: day(-90))
        state.preferences = preferences
        for offset in from..<until where [2, 4, 6].contains(calendar.component(.weekday, from: day(offset))) {
            add(&state, offset, feeling: feeling)
        }
        return state
    }
    @discardableResult
    static func add(_ state: inout SavedState, _ offset: Int, feeling: WorkoutFeeling? = .justRight,
                    kind: WorkoutKind = .walkRun, share: Double = 1) -> WorkoutRecord {
        let plan = TrainingEngine.plan(state: state, at: day(offset), kind: kind)
        var workout = WorkoutRecord(date: day(offset), title: plan.title, seconds: plan.totalSeconds * share,
                                    distanceKM: plan.totalSeconds * share / 600, effort: .moderate)
        workout.training = TrainingFeedback(stage: plan.stage, plannedSeconds: plan.totalSeconds, feeling: feeling, plan: plan)
        state.workouts.append(workout)
        return workout
    }
    static func why(_ state: SavedState, _ offset: Int) -> (plan: TrainingPlan, why: TodayReading.Why) {
        let plan = TrainingEngine.plan(state: state, at: day(offset))
        return (plan, TodayReading.why(plan, state: state, outlook: TrainingEngine.outlook(state: state), now: day(offset)))
    }

    // MARK: Why this session

    @Test static func addedJoggingIsExact() throws {
        // Starting session Monday, repeat Wednesday, step up Friday.
        let state = runner(from: 0, until: 4)
        let (plan, why) = why(state, 4)
        try #require(plan.adjustment == .increase)
        let before = try #require(state.workouts.last?.training?.plan)
        let added = Int(plan.jogSeconds - before.jogSeconds)
        #expect(added > 0 && Double(added) <= before.jogSeconds * 0.1)
        #expect(why.reason == "\(added) more seconds of jogging than last time, within the 10% guide.")
        #expect(!why.showsReason && !why.showsCardio && why.hasMore)
        // The saved reason stays the engine's own.
        #expect(plan.reason == "More jogging based on recent workouts.")
    }

    @Test static func joggingAmounts() {
        #expect(TodayReading.moreJogging(40) == "40 more seconds of jogging")
        #expect(TodayReading.moreJogging(60) == "1 more minute of jogging")
        #expect(TodayReading.moreJogging(120) == "2 more minutes of jogging")
        #expect(TodayReading.moreJogging(80) == "1 min 20 sec more jogging")
    }

    @Test static func changedSessionsShowTheirReason() {
        var state = runner(from: 0, until: 3)
        #expect(!why(state, 4).why.showsReason) // an ordinary step
        state.workouts[state.workouts.count - 1].training?.feeling = .tooMuch
        #expect(why(state, 4).plan.adjustment == .easier && why(state, 4).why.showsReason)
        state.workouts[state.workouts.count - 1].training?.feeling = .hard
        let hard = why(state, 4)
        #expect(hard.plan.adjustment == .hold && hard.why.showsReason)
        #expect(hard.why.reason == "Same session today. Your last session felt hard.")
        // After a break.
        let away = runner(from: -14, until: -8)
        #expect(why(away, 4).plan.adjustment == .returning && why(away, 4).why.showsReason)
        // A plain repeat and a first session stay behind "Why this session".
        #expect(!why(runner(from: 0, until: 1), 2).why.showsReason)
        #expect(!why(runner(from: 0, until: 0), 0).why.showsReason)
    }

    @Test static func intervalsOffIsNeverHidden() {
        var state = runner(from: -14, until: 0, level: .twentyMinutes, minutes: 45)
        state.preferences?.intervalScreening = IntervalScreening(date: day(-20), medical: true)
        let (plan, why) = why(state, 0)
        #expect(plan.cardioPhase != .build && !plan.isInterval)
        #expect(why.showsCardio && why.cardio.contains("interval sessions are off until you get medical advice"))
        // Build doesn't have interval sessions to turn off.
        var build = runner(from: 0, until: 3)
        build.preferences?.intervalScreening = IntervalScreening(date: day(-20), medical: true)
        #expect(!self.why(build, 4).why.showsCardio)
    }

    // MARK: Done today

    static func outcome(_ state: SavedState, _ offset: Int) -> String? {
        TodayReading.outcome(state.workouts.last!, state: state, now: day(offset, hour: 12))
    }

    @Test static func outcomeFollowsTheEngine() {
        // Monday starts, Wednesday is the second finished session: Friday adds jogging.
        var state = runner(from: 0, until: 1)
        #expect(outcome(state, 0) == "This session counted. One more adds jogging.")
        add(&state, 2)
        #expect(outcome(state, 2) == "This session counted. Your next one adds jogging.")
        let friday = TrainingEngine.plan(state: state, at: day(4))
        #expect(friday.jogSeconds > state.workouts.last!.training!.plan!.jogSeconds)
    }

    @Test static func outcomeCountsTheWeekOtherwise() {
        // A Hard rating, an unfinished session and an easy walk don't move the jogging forward.
        var state = runner(from: 0, until: 1)
        add(&state, 2, feeling: .hard)
        #expect(outcome(state, 2) == "This session counted. That's 2 of 3 this week.")
        state = runner(from: 0, until: 1)
        add(&state, 2, share: 0.6)
        #expect(outcome(state, 2) == "This session counted. That's 2 of 3 this week.")
        state = runner(from: 0, until: 1)
        add(&state, 2, kind: .walk)
        #expect(outcome(state, 2) == "This session counted. That's 2 of 3 this week.")
        // An interval session.
        state = runner(from: -21, until: 0, level: .twentyMinutes, minutes: 45)
        var found = false
        for offset in [0, 2, 4] {
            let workout = add(&state, offset)
            if workout.training?.plan?.isInterval == true {
                found = true
                #expect(outcome(state, offset) == "This session counted. That's \(offset / 2 + 1) of 3 this week.")
            }
        }
        #expect(found)
    }

    @Test static func outcomeForExtrasAndShortWorkouts() {
        // A fourth day in a three-day week is extra; so is anything while the plan is paused.
        var state = runner(from: 0, until: 5)
        add(&state, 5)
        #expect(outcome(state, 5) == "This session counted.")
        state = runner(from: 0, until: 1)
        state.preferences?.planPaused = true
        #expect(outcome(state, 0) == "This session counted.")
        // Under 10 minutes and sample data say nothing.
        state = runner(from: 0, until: 1)
        state.workouts[0].seconds = 599
        #expect(outcome(state, 0) == nil)
        state = runner(from: 0, until: 1)
        state.isDemo = true
        #expect(outcome(state, 0) == nil)
    }

    // MARK: This week

    @Test static func weekCountsDifferentDays() {
        func count(_ offsets: [Int], seconds: Double = 1800) -> TodayReading.WeekSessions {
            var state = runner(from: 0, until: 0)
            state.workouts = offsets.map { WorkoutRecord(date: day($0), title: "Walk", seconds: seconds, effort: .light) }
            return TodayReading.weekSessions(state, now: day(6))
        }
        #expect(count([]).text == "0 of 3 sessions")
        #expect(count([1]).text == "1 of 3 sessions") // moved from Monday to Tuesday
        #expect(count([0, 0, 2]).text == "2 of 3 sessions") // two on one day
        #expect(count([0, 1, 2, 3, 4]).text == "3 of 3 sessions") // never more than planned
        #expect(count([0], seconds: 599).text == "0 of 3 sessions")
        #expect(count([-1, 7]).text == "0 of 3 sessions") // last Sunday and next Monday
        #expect(TodayReading.WeekSessions(days: 1, planned: 1).text == "1 of 1 session")
    }

    // MARK: The cardio age

    @Test static func whatMovesTheNumber() {
        let now = day(0)
        #expect(TodayReading.moves(.appleHealth, now: now) == "A fitness check or a new Apple Health VO₂ max moves this.")
        #expect(TodayReading.moves(.estimate, now: now) == "Workouts don't move this. A fitness check does.")
        let next = day(20)
        #expect(TodayReading.moves(.measured(nextCheck: next), now: now)
            == "Workouts don't move this. Your next check does, \(next.formatted(.dateTime.month(.abbreviated).day())).")
        #expect(TodayReading.moves(.measured(nextCheck: day(-1)), now: now) == "Workouts don't move this. Your check is due.")
        // Never points to a check while symptoms hold workouts.
        #expect(!TodayReading.moves(.measured(nextCheck: day(-1)), safetyHold: true, now: now).contains("due"))
    }

    @Test static func sourceNamesTheTestPlainly() {
        let test = FieldTestPerformance(kind: .rockport, age: 42, maleStudyGroup: false, weightKG: 70,
                                        elapsedSeconds: 900, measuredMeters: 1609.344, finishPulse: 140)
        let check = FitnessResult(date: day(-3), vo2max: 34, source: test.sourceKey, fieldTest: test)
        let date = day(-3).formatted(.dateTime.month(.abbreviated).day())
        #expect(TodayReading.source(check, now: day(0)) == "One-mile walk · \(date)")
        let lab = FitnessResult(date: day(-3), vo2max: 34, source: "Laboratory test")
        #expect(TodayReading.source(lab, now: day(0)) == "Laboratory test · \(date)")
        // A result from over 300 days ago shows its year.
        #expect(TodayReading.source(lab, now: day(400)).hasSuffix("2026"))
    }

    // MARK: A due check

    @Test static func checkStopsLeadingAfterThreeSkips() {
        let due = day(0)
        #expect(!CheckSkips.leads(nil, due: day(1), now: day(0)))
        #expect(CheckSkips.leads(nil, due: due, now: day(1)))
        var skips: CheckSkips?
        for offset in [1, 2, 4] {
            #expect(CheckSkips.leads(skips, due: due, now: day(offset)))
            skips = CheckSkips.skipping(skips, due: due, now: day(offset))
            // The session stays for the rest of that day.
            #expect(!CheckSkips.leads(skips, due: due, now: day(offset, hour: 23)))
        }
        #expect(!CheckSkips.leads(skips, due: due, now: day(6)))
        // The next check starts over.
        #expect(CheckSkips.leads(skips, due: day(35), now: day(36)))
        #expect(CheckSkips.skipping(skips, due: day(35), now: day(36)).count == 1)
    }

    // MARK: Units

    @Test(arguments: [("en_US", RunUnits.imperial), ("en_GB", .metric), ("en_CA", .metric), ("en_AU", .metric),
                      ("en_NZ", .metric), ("en_SG", .metric)])
    static func newProfilesStartInTheRegionsUnits(_ region: (id: String, units: RunUnits)) {
        let locale = Locale(identifier: region.id)
        #expect(RunnerPreferences.unsaved(isNew: true, locale: locale).units == region.units)
        // A profile from before units were saved keeps miles and pounds anywhere.
        #expect(RunnerPreferences.unsaved(isNew: false, locale: locale) == RunnerPreferences())
        #expect(RunnerPreferences().units == .imperial)
    }
}
