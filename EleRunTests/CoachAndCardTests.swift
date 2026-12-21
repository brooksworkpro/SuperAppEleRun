import Foundation
import Testing
@testable import EleRun

@Suite enum CoachAndCardTests {
    typealias Fixture = ElevationExperienceChecks

    @Test static func transcriptFollowsTheSelectedRecording() {
        for note in CoachMoment.allCases {
            for voice in CoachVoice.allCases {
                let text = note.transcript(for: voice)
                #expect(!text.isEmpty)
                if voice.language == "Spanish" {
                    #expect(text == note.transcript(for: .pedroSpanish))
                    #expect(text != note.message)
                } else {
                    #expect(text == note.message)
                }
            }
        }
        #expect(CoachMoment.returning.transcript(for: .oliviaSpanish).hasPrefix("Qué bueno"))
        #expect(CoachMoment.ghostLead.transcript(for: .pedroSpanish).contains("GPS"))
    }

    private static func memory(_ history: [WorkoutRecord], demo: Bool = false,
                               adjustment: TrainingAdjustment? = nil) throws -> CoachMemory {
        var plan = try #require(Fixture.run().repeatPlan)
        plan.adjustment = adjustment
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return CoachMemory(plan: plan, history: history, before: Fixture.now, isDemo: demo, calendar: calendar)
    }

    @Test static func remembersTheRecordedClockWithoutPenalizingAChangedTitle() throws {
        var run = Fixture.run(days: 1, seconds: 420)
        run.seconds = 600
        run.training?.plan?.phases[1] = WorkoutPhase(id: 18, title: "Trote", seconds: 120, cue: "", kind: .jog)
        let result = try memory([run])
        #expect(result.approach == .easeBack)
        #expect(result.reminder == "Last time on this plan, you finished 1 of 2 jogs.")
        run.training?.plan?.phases[1].kind = .walk
        #expect(try memory([run]) == CoachMemory())
        let early = try memory([Fixture.run(days: 1, seconds: 65)])
        #expect(early.reminder?.contains("01:05 of warm-up") == true)
    }

    @Test static func recentHardEffortOverridesEarlierSuccess() throws {
        var changed = Fixture.run(days: 1)
        changed.training?.plan?.phases[1] = WorkoutPhase(id: 3, title: "Easy jog", seconds: 150, cue: "")
        changed.training?.feeling = .tooMuch
        let previous = Fixture.run(days: 2)
        let result = try memory([previous, changed, Fixture.run(days: 5, seconds: 75)])
        #expect(result.approach == .easeBack)
        #expect(result.reminder?.contains("2 of 2 jogs") == true)
        #expect(try memory([previous]).approach == .steady)
        #expect(try memory([changed]).reminder == nil)
    }

    @Test static func returningUsesLocalDatesAndIgnoresFutureWorkouts() throws {
        var week = Fixture.run(days: 7)
        week.date.addTimeInterval(60)
        let result = try memory([week, Fixture.run(days: -1)])
        #expect(result.approach == .returning)
        #expect(result.reminder?.contains("Welcome back") == true)
        #expect(try memory([Fixture.run(days: 6)]).approach == .steady)
        #expect(try memory([week], demo: true) == CoachMemory())
        #expect(try memory([week], adjustment: .symptoms) == CoachMemory())
    }

    @Test static func neverInventsCompletions() throws {
        var manual = Fixture.run(days: 1)
        manual.capture = nil
        var invalid = Fixture.run(days: 2)
        invalid.capture?.recordedSeconds = .infinity
        #expect(try memory([manual, invalid, Fixture.run(), Fixture.run(days: -1)]) == CoachMemory())
        #expect(try memory([manual, Fixture.run(days: 16)]) == CoachMemory())
    }

    @Test static func onlyAdaptiveTipsOnEasyPhasesChange() throws {
        let previous = try memory([Fixture.run(days: 1, seconds: 250)])
        let jog = Fixture.steps[1]
        func tips(_ phase: WorkoutPhase, _ focus: CoachFocus = .adaptive,
                  hill: Bool = false, recovery: Bool = false) -> [CoachCue] {
            previous.cues(focus: focus, phase: phase, adjustment: .hold, mode: .outdoor,
                          uphill: hill, recovering: recovery)
        }
        #expect(tips(jog) == [.easyReminder, .formBreath, .talkTest])
        #expect(tips(jog, hill: true) == [.hill])
        #expect(tips(jog, recovery: true) == [.formBreath, .easyReminder])
        var hard = jog
        hard.intensity = .hard
        #expect(tips(hard).isEmpty)
        for phase in [Fixture.steps[0], jog, Fixture.steps[4]] {
            for focus in CoachFocus.allCases where phase != jog || focus != .adaptive {
                let expected = focus.cues(for: phase, adjustment: .hold, mode: .outdoor, uphill: false, recovering: false)
                #expect(tips(phase, focus) == expected)
            }
        }
    }

    private static func highlight(_ run: WorkoutRecord, _ history: [WorkoutRecord] = [],
                                  demo: Bool = false) throws -> ClimbHighlight? {
        let recap = try #require(TrainingRecap(run))
        return ClimbHighlight.earned(run, recap: recap, history: history + [run], isDemo: demo)
    }

    @Test static func jogHighlightsUseOnlyFinishedIntervals() throws {
        var early = Fixture.run(seconds: 239)
        early.seconds = 600
        #expect(try highlight(early) == nil)
        let full = Fixture.run()
        #expect(try highlight(full)?.title == "First full jog interval")
        #expect(try highlight(full, demo: true) == nil)
        var longer = Fixture.steps
        longer[1] = WorkoutPhase(id: 3, title: "Easy jog", seconds: 150, cue: "")
        let result = try highlight(Fixture.run(phases: longer), [Fixture.run(days: 2)])
        #expect(result?.title == "Longest jog interval")
        #expect(result?.detail.contains("02:30") == true)
    }

    @Test static func comparesLatestMatchingPlanOnly() throws {
        let old = Fixture.run(days: 3)
        let recent = Fixture.run(days: 1, seconds: 420)
        let now = Fixture.run()
        let result = try highlight(now, [old, recent, Fixture.run(days: -1)])
        #expect(result?.title == "More intervals finished")
        #expect(try highlight(now, [old]) == nil)
        var other = recent
        other.training?.plan?.phases[2].intensity = .hard
        #expect(try highlight(now, [other]) == nil)
    }

    @Test static func onlyReliableOriginalDistancesEarnFirsts() throws {
        let earlier = Fixture.run(days: 1)
        var five = Fixture.run(meters: 5000, seconds: 1800)
        #expect(try highlight(five, [earlier]) == nil)
        five.capture = Fixture.route(5000, rate: 0.36)
        #expect(try highlight(five, [earlier])?.title == "First recorded 5K")
        var old = Fixture.run(days: 2, meters: 5050)
        old.distanceWasEdited = true
        old.distanceKM = 1
        #expect(try highlight(five, [earlier, old]) == nil)
        old.capture = nil
        old.distanceKM = 5.2
        #expect(try highlight(five, [earlier, old]) == nil)
        five.capture?.gaps = 1
        #expect(try highlight(five, [earlier]) == nil)
        five.capture?.gaps = 0
        five.distanceWasEdited = true
        #expect(try highlight(five, [earlier]) == nil)
        five.distanceWasEdited = nil
        five.seconds = 600
        #expect(try highlight(five, [earlier]) == nil)
    }

    @Test static func mileThresholdDoesNotRoundUp() throws {
        let earlier = Fixture.run(days: 1)
        var mile = Fixture.run(meters: 1610, seconds: 805)
        mile.capture = Fixture.route(1610)
        #expect(try highlight(mile, [earlier])?.title == "First recorded mile")
        mile.distanceKM = 1.609
        mile.capture?.distanceMeters = 1609
        #expect(try highlight(mile, [earlier]) == nil)
    }

    @Test static func cardUsesTheChosenUnitsAndCanHideBothMetrics() throws {
        let run = Fixture.run(meters: 5000, seconds: 1800)
        let metric = try #require(ClimbCardData(run, units: .metric, includeDistance: true))
        let miles = try #require(ClimbCardData(run, units: .imperial, includeDistance: true))
        #expect(metric.active == "30:00")
        #expect(metric.unit == "km")
        #expect(metric.pace == "06:00")
        #expect(miles.unit == "mi")
        #expect(miles.pace == "09:39")
        let hidden = try #require(ClimbCardData(run, units: .metric, includeDistance: false))
        #expect(hidden.distance == nil && hidden.unit == nil && hidden.pace == nil)
        #expect(hidden.description == "Active time 30:00.")
    }

    @Test static func cardNeverUsesPrivateFields() {
        let run = Fixture.run()
        let safe = ClimbCardData(run, units: .imperial, includeDistance: true)
        var privateRun = run
        privateRun.id = UUID()
        privateRun.title = "Full name"
        privateRun.date = Date.distantPast
        privateRun.note = "Private note"
        privateRun.capture = Fixture.route(1000)
        privateRun.capture?.heartRate = [HeartReading(date: Fixture.now, bpm: 145)]
        privateRun.training = nil
        #expect(ClimbCardData(privateRun, units: .imperial, includeDistance: true) == safe)
    }

    @Test static func missingAndInvalidMetricsDoNotBecomeZeros() {
        var run = Fixture.run(seconds: 5450)
        for km in [0, 0.001, -1, .infinity, .nan, 510] {
            run.distanceKM = km
            #expect(ClimbCardData(run, units: .metric, includeDistance: true)?.description == "Active time 1:30:50.")
        }
        run.distanceKM = nil
        run.distanceWasEdited = true
        #expect(ClimbCardData(run, units: .metric, includeDistance: true)?.distance == nil)
        for seconds in [0, -1, .infinity, .nan, 86_401] {
            run.seconds = seconds
            #expect(ClimbCardData(run, units: .metric, includeDistance: true) == nil)
        }
    }
}
