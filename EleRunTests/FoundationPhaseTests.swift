import Foundation
import Testing
@testable import EleRun

@Suite enum FoundationPhaseTests {
    static let start = Date(timeIntervalSince1970: 1_780_000_000)
    static func at(_ seconds: Double) -> Date { start.addingTimeInterval(seconds) }

    @Test static func twilightFollowsLocalClockWithNoMidnightJump() throws {
        var clock = Calendar(identifier: .gregorian)
        clock.timeZone = .gmt
        let midnight = try #require(clock.date(from: .init(year: 2026, month: 12, day: 21)))
        func date(_ hour: Double) -> Date { midnight.addingTimeInterval(3600 * hour) }
        func sky(_ hour: Double) -> ClimbTwilight { ClimbTwilight(at: date(hour), calendar: clock) }
        #expect(sky(0).nightFraction == sky(23.75).nightFraction)
        #expect(sky(4).nightFraction == 1)
        #expect(sky(5).nightFraction == 0.5 && sky(5).warmth == 1 && sky(5).isDawn)
        #expect(sky(6).nightFraction == 0 && sky(12).warmth == 0)
        #expect(sky(20).nightFraction == 0)
        #expect(sky(21).nightFraction == 0.5 && sky(21).warmth == 1 && !sky(21).isDawn)
        #expect(sky(22).nightFraction == 1)
        #expect(ClimbTwilight.nextUpdate(after: date(3), calendar: clock) == date(4))
        #expect(ClimbTwilight.nextUpdate(after: date(21), calendar: clock) == date(21).addingTimeInterval(300))
        #expect(ClimbTwilight.nextUpdate(after: date(22), calendar: clock) == date(28))
        clock.timeZone = try #require(TimeZone(secondsFromGMT: 3 * 3600))
        #expect(ClimbTwilight(at: date(2), calendar: clock).nightFraction == 0.5)
    }

    @Test static func starsFadeByBrightnessAndSettleOnTheStaticFrame() {
        #expect(ClimbTwilight.visibility(darkness: 0, brightness: 1, seconds: nil) == 0)
        #expect(ClimbTwilight.visibility(darkness: 0.45, brightness: 1, seconds: nil) == 1)
        #expect(ClimbTwilight.visibility(darkness: 0.45, brightness: 0, seconds: nil) == 0)
        for i in 0...100 {
            let brightness = Double(i) / 100
            let early = ClimbTwilight.visibility(darkness: 1, brightness: brightness, seconds: 0)
            let settled = ClimbTwilight.visibility(darkness: 1, brightness: brightness, seconds: 21)
            let still = ClimbTwilight.visibility(darkness: 1, brightness: brightness, seconds: nil)
            #expect(early < settled)
            #expect(still == settled)
            #expect((0...1).contains(still))
        }
    }

    @Test static func recoveryWhilePausedKeepsOneBoundaryAndLaterHeartReadings() throws {
        let capture = WorkoutCapture(mode: .outdoor, startedAt: start,
                                     pauses: [.init(start: at(90))])
        var session = ActiveSession(startedAt: start, kind: .walkRun, accumulated: 90,
                                    capture: capture, checkpoint: at(102), autoPaused: true)
        for _ in 0..<3 {
            session = try JSONDecoder().decode(ActiveSession.self, from: JSONEncoder().encode(session))
            session.recoverAtCheckpoint()
            #expect(session.capture?.pauses == [WorkoutPause(start: at(90))])
            #expect(session.isPaused && session.autoPaused == false && session.recovered == true)
            #expect(session.elapsed(at: at(149)) == 90)
        }
        let resumed = session.changePause(false, automatic: false, at: at(150))
        #expect(resumed)
        var recorded = try #require(session.capture)
        recorded.finishedAt = at(180)
        let window = try #require(WorkoutHeartRateWindow(recorded))
        #expect(!window.includes(.init(date: at(149), bpm: 130)))
        #expect(window.includes(.init(date: at(150), bpm: 132)))
        #expect(window.includes(.init(date: at(160), bpm: 142)))
        #expect(window.activeIntervals.map(\.duration) == [90, 30])
        #expect(session.elapsed(at: at(180)) == 120)
    }

    @Test static func clockAndPauseHistorySurviveTheFirstWriteTogether() throws {
        var session = ActiveSession(startedAt: start, kind: .walkRun, resumedAt: start,
                                    capture: WorkoutCapture(mode: .indoor, startedAt: start))
        session.changePause(true, automatic: true, at: at(60))
        session.changePause(true, automatic: false, at: at(80))
        let paused = try JSONDecoder().decode(ActiveSession.self, from: JSONEncoder().encode(session))
        #expect(paused.capture?.pauses == [WorkoutPause(start: at(60))])
        session.changePause(false, automatic: false, at: at(90))
        var resumed = try JSONDecoder().decode(ActiveSession.self, from: JSONEncoder().encode(session))
        #expect(resumed.capture?.pauses == [WorkoutPause(start: at(60), end: at(90))])
        resumed.checkpoint = at(130)
        resumed.recoverAtCheckpoint()
        #expect(resumed.capture?.pauses == [.init(start: at(60), end: at(90)), .init(start: at(130))])
        #expect(resumed.elapsed(at: at(300)) == 100)
    }

    @Test static func olderDuplicateOpenPausesDoNotEraseAFinishedJog() throws {
        var run = ElevationExperienceChecks.run(seconds: 300)
        let pauses = [WorkoutPause(start: at(10), end: at(20)), .init(start: at(60)), .init(start: at(70))]
        var session = ActiveSession(startedAt: start, kind: .walkRun, accumulated: 50,
                                    capture: .init(mode: .outdoor, startedAt: start, pauses: pauses),
                                    checkpoint: at(80))
        session.recoverAtCheckpoint()
        session.changePause(false, automatic: false, at: at(90))
        #expect(session.capture?.pauses == [pauses[0], .init(start: at(60), end: at(90))])
        run.capture?.startedAt = start
        run.capture?.pauses = try #require(session.capture?.pauses)
        #expect(TrainingRecap(run)?.longestFinishedJog == 120)
    }

    @Test static func legacyOpenPauseFollowedByAClosedDuplicatePreservesTheNextPause() {
        let capture = WorkoutCapture(mode: .outdoor, startedAt: start, pauses: [
            .init(start: at(30)), .init(start: at(40), end: at(60)), .init(start: at(90), end: at(100))
        ])
        var session = ActiveSession(startedAt: start, kind: .walk, accumulated: 60, resumedAt: at(100),
                                    capture: capture, checkpoint: at(120))
        session.recoverAtCheckpoint()
        #expect(session.capture?.pauses == [.init(start: at(30), end: at(60)),
                                            .init(start: at(90), end: at(100)), .init(start: at(120))])
        #expect(session.elapsed(at: at(500)) == 80)
    }

    @Test static func recoverAnOlderResumeSavedJustBeforeItsPauseWasClosed() {
        let capture = WorkoutCapture(mode: .indoor, startedAt: start, pauses: [.init(start: at(30))])
        var session = ActiveSession(startedAt: start, kind: .walk, accumulated: 30, resumedAt: at(60),
                                    capture: capture, checkpoint: at(75))
        session.recoverAtCheckpoint()
        #expect(session.capture?.pauses == [.init(start: at(30), end: at(60)), .init(start: at(75))])
        #expect(session.elapsed(at: at(120)) == 45)
    }

    @Test static func losingHeadphonesDuringAutoPauseRequiresExplicitResume() throws {
        var session = ActiveSession(startedAt: start, kind: .walkRun, resumedAt: start)
        let autoPaused = session.changePause(true, automatic: true, at: at(90))
        #expect(autoPaused)
        let manualOverride = session.changePause(true, automatic: false, at: at(110))
        #expect(manualOverride)
        #expect(session.isPaused && session.autoPaused == false)
        let data = try JSONEncoder().encode(session)
        var recovered = try JSONDecoder().decode(ActiveSession.self, from: data)
        let unwantedResume = recovered.changePause(false, automatic: true, at: at(120))
        #expect(!unwantedResume)
        let duplicatePause = recovered.changePause(true, automatic: true, at: at(130))
        #expect(!duplicatePause)
        #expect(recovered.elapsed(at: at(145)) == 90)
        let manualResume = recovered.changePause(false, automatic: false, at: at(150))
        #expect(manualResume)
        #expect(recovered.elapsed(at: at(157)) == 97)
    }

    @Test static func resumedSegmentRejectsStaleOrFutureSamples() {
        var session = ActiveSession(startedAt: start, kind: .walk, resumedAt: start)
        #expect(!session.acceptsLiveSample(at: at(-1), now: start))
        #expect(session.acceptsLiveSample(at: start, now: start))
        session.changePause(true, automatic: true, at: at(40))
        #expect(!session.acceptsLiveSample(at: at(42), now: at(43)))
        let autoResume = session.changePause(false, automatic: true, at: at(60))
        #expect(autoResume)
        #expect(!session.acceptsLiveSample(at: at(59.9), now: at(62)))
        #expect(!session.acceptsLiveSample(at: at(63), now: at(62)))
        #expect(session.acceptsLiveSample(at: at(60), now: at(62)))
        #expect(!session.acceptsLiveSample(at: at(1220), now: at(1220)))
    }

    @Test static func wristInterruptionKeepsOriginalPauseBoundary() throws {
        var clock = OfflineClock(started: start)
        clock.pause(at: at(10), automatic: true)
        clock.pause(at: at(15), automatic: false)
        #expect(clock.current?.start == at(10) && clock.breaks.count == 1)
        let data = try JSONEncoder().encode(clock)
        var restored = try JSONDecoder().decode(OfflineClock.self, from: data)
        var motion = WristMotion()
        for i in 20...27 {
            #expect(motion.observe(speed: 2, at: at(Double(i)), clock: restored) == nil)
        }
        restored.resume(at: at(30))
        #expect(restored.elapsed(at: at(31)) == 11)
    }

    @Test static func coachRecallsOnlyRecordedMatchingIntervals() throws {
        let prior = ElevationExperienceChecks.run(days: 1)
        let plan = try #require(prior.repeatPlan)
        func memory(_ past: WorkoutRecord) -> CoachMemory {
            CoachMemory(plan: plan, history: [past], before: ElevationExperienceChecks.now, isDemo: false)
        }
        var options = WorkoutOptions()
        let steady = memory(prior)
        #expect(steady.previousJogs == 2)
        #expect(steady.opening(options: options, first: plan.phases.first, remaining: 120) == "opening_jogs2")
        #expect(steady.opening(options: options, first: plan.phases[1], remaining: 60) == nil)
        #expect(steady.opening(options: options, first: plan.phases.first, remaining: 15) == nil)
        let short = memory(ElevationExperienceChecks.run(days: 1, seconds: 180))
        #expect(short.previousJogs == nil)
        #expect(short.opening(options: options, first: plan.phases.first, remaining: 120) == "opening_easeBack")
        let returning = memory(ElevationExperienceChecks.run(days: 9))
        #expect(returning.opening(options: options, first: plan.phases.first, remaining: 120) == "moment_returning")
        options.voice = false
        #expect(steady.opening(options: options, first: plan.phases.first, remaining: 120) == nil)
        options.voice = true
        options.chatty = false
        #expect(steady.opening(options: options, first: plan.phases.first, remaining: 120) == nil)
        options.chatty = true
        options.focus = .breathing
        #expect(steady.opening(options: options, first: plan.phases.first, remaining: 120) == nil)
        #expect(Set(CoachMemory.openingNames).count == 9)
    }

    @Test static func thirdDayNoteIsNotRepeatedDuringTheSameDay() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = .gmt
        let monday = MondayWeek.containing(start, calendar: cal).start
        func item(_ hour: Int) -> WorkoutRecord {
            var row = ElevationExperienceChecks.run()
            row.date = monday.addingTimeInterval(Double(hour * 3600))
            return row
        }
        let history = [item(7),item(32),item(55)]
        let first = CoachMoment.finish(history[2], highlight: nil, summit: false, reward: false, history: history, calendar: cal)
        let second = CoachMoment.finish(item(61), highlight: nil, summit: false, reward: false, history: history, calendar: cal)
        #expect(first == .consistency)
        #expect(second == .completion)
    }

    @Test static func ghostLeadNeedsAFreshMatchedPointAtSave() throws {
        let ghost = try ElevationExperienceChecks.ghost()
        let date = ElevationExperienceChecks.now
        var record = ElevationExperienceChecks.run(meters: 100, seconds: 40)
        record.capture = ElevationExperienceChecks.route(100, rate: 0.4)
        record.capture?.finishedAt = date.addingTimeInterval(35)
        record.capture?.pauses = [.init(start: date.addingTimeInterval(1))]
        #expect(ghost.leadAtLastFix(record) == 10)
        #expect(CoachMoment.finish(record, highlight: nil, summit: false, reward: false,
                                   history: [], ghostLead: 10) == .ghostLead)
        record.distanceWasEdited = true
        #expect(ghost.leadAtLastFix(record) == nil)
        record.distanceWasEdited = nil
        record.capture?.pauses = []
        #expect(ghost.leadAtLastFix(record) == nil)
        record.capture?.finishedAt = date
        record.capture?.gaps = 1
        #expect(ghost.leadAtLastFix(record) == nil)
        record.capture?.gaps = 0
        record.capture?.points[20].longitude = 1
        #expect(ghost.leadAtLastFix(record) == nil)
    }

    @Test static func aPauseInsideAJogCountsAsTrainingButNotAsUninterrupted() throws {
        var run = ElevationExperienceChecks.run(seconds: 300)
        run.capture?.startedAt = start
        run.capture?.pauses = [.init(start: at(60), end: at(90)), .init(start: at(200), end: at(230))]
        let recap = try #require(TrainingRecap(run))
        #expect(recap.completed == 1)
        #expect(recap.longestFinishedJog == nil)
        #expect(ClimbHighlight.earned(run, recap: recap, history: [], isDemo: false) == nil)
        run.capture?.pauses = [.init(start: at(60), end: at(90)), .init(start: at(150), end: at(170)),
                               .init(start: at(290), end: nil)]
        #expect(TrainingRecap(run)?.longestFinishedJog == 120)
        run.capture?.startedAt = nil
        #expect(TrainingRecap(run)?.longestFinishedJog == nil)
    }

    @Test static func sundayRecapSurvivesMidnightAndUsesLocalCalendar() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = try #require(TimeZone(identifier: "America/New_York"))
        let sunday = try #require(cal.date(from: .init(year: 2026, month: 3, day: 8)))
        let monday = try #require(cal.date(byAdding: .day, value: 1, to: sunday))
        #expect(PerformanceReport.recapSunday(at: sunday, calendar: cal) == sunday)
        #expect(PerformanceReport.recapSunday(at: monday, calendar: cal) == sunday)
        #expect(PerformanceReport.recapSunday(at: sunday.addingTimeInterval(-1), calendar: cal) < sunday)
        var first = ElevationExperienceChecks.run(meters: 1000)
        first.date = sunday
        var previous = ElevationExperienceChecks.run(meters: 950)
        previous.date = try #require(cal.date(byAdding: .day, value: -7, to: sunday))
        var next = ElevationExperienceChecks.run(meters: 2000)
        next.date = monday
        let r = PerformanceReport([first, first, previous, next], weekOf: sunday, now: monday, calendar: cal)
        let report = r.recap(units: .metric)
        #expect(r.current.records.count == 1)
        #expect(report.count == 3 && report[0].contains("1 workout."))
        #expect(report[2].contains("32 sec/km faster"))
        let sparse = PerformanceReport([first], weekOf: sunday, now: monday, calendar: cal)
        #expect(!sparse.recap(units: .metric).joined().contains("faster"))
        #expect(PerformanceReport([], weekOf: sunday, now: monday, calendar: cal).recap(units: .imperial).isEmpty)
    }
}
