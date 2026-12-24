import Foundation
import Testing
@testable import EleRun

@Suite enum SessionExperienceTests {
    static let start = Date(timeIntervalSince1970: 1_760_000_000)
    static func at(_ seconds: Double) -> Date { start.addingTimeInterval(seconds) }

    static let phases = [
        WorkoutPhase(id: 0, title: "Warm up", seconds: 10, cue: ""),
        WorkoutPhase(id: 3, title: "Brisk walk", seconds: 20, cue: "", kind: .walk, intensity: .hard),
        WorkoutPhase(id: 9, title: "Walk", seconds: 10, cue: "", kind: .walk),
        WorkoutPhase(id: 11, title: "Brisk walk", seconds: 20, cue: "", kind: .walk, intensity: .hard)
    ]

    static func record(_ capture: WorkoutCapture) -> WorkoutRecord {
        let plan = TrainingPlan(stage: 0, title: "Test", reason: "", phases: phases)
        let feedback = TrainingFeedback(stage: 0, plannedSeconds: 60, plan: plan)
        return WorkoutRecord(date: start, title: "Test", seconds: 60, effort: .moderate,
                             capture: capture, training: feedback)
    }

    static func point(_ time: Double, _ longitude: Double, segment: Int = 0, wall: Double? = nil) -> RoutePoint {
        RoutePoint(latitude: 40, longitude: longitude, accuracy: 3, date: at(wall ?? time),
                   elapsed: time, segment: segment, phase: "Walk", cumulativeDistanceMeters: time * 2)
    }

    @Test static func boundariesMatchLiveClock() {
        let plan = TrainingPlan(stage: 0, title: "Test", reason: "", phases: phases)
        let session = ActiveSession(startedAt: start, kind: .walk, resumedAt: start, plan: plan)
        let line = SessionTimeline(phases)
        for second in 0...60 {
            #expect(line.step(at: Double(second))?.phase == session.phase(at: at(Double(second))).0)
        }
        #expect(line.position(of: line.steps[3]) == "Brisk walk 2 of 2")
        #expect(line.position(of: line.steps[2]) == "Walk")
        #expect(line.steps[1].height > line.steps[2].height)
        #expect(line.time(at: -0.5) == 0)
        #expect(line.time(at: 0.75) == 45)
        #expect(line.time(at: 1.5) == 60)
        #expect(line.time(at: .nan) == 0)
    }

    @Test static func partialRecordingsKeepOriginalClock() throws {
        let capture = WorkoutCapture(mode: .indoor, startedAt: start, finishedAt: at(25), recordedSeconds: 25)
        var workout = record(capture)
        workout.date = at(86400)
        workout.seconds = 180
        let replay = try #require(WorkoutReplay(workout: workout, capture: capture))
        #expect(replay.timeline.duration == 25)
        #expect(replay.timeline.steps.map(\.duration) == [10, 15])
        #expect(replay.timeline.steps.last?.phase.seconds == 20)
        #expect(!replay.hasRoute)
        #expect(replay.pulses.isEmpty)
        #expect(SessionTimeline(phases, through: 10).steps.count == 1)
        #expect(SessionTimeline(phases, through: 120).duration == 60)
    }

    @Test static func noManufacturedTimeline() {
        var capture = WorkoutCapture(mode: .outdoor)
        #expect(WorkoutReplay.recordedTimeline(record(capture)) == nil)
        capture.recordedSeconds = .infinity
        #expect(WorkoutReplay.recordedTimeline(record(capture)) == nil)
        capture.recordedSeconds = 60
        var manual = record(capture)
        manual.training = nil
        #expect(WorkoutReplay.recordedTimeline(manual) == nil)
        let bad = WorkoutPhase(id: 1, title: "Bad", seconds: .nan, cue: "")
        #expect(SessionTimeline([bad]).steps.isEmpty)
        #expect(SessionTimeline([]).step(at: 0) == nil)
    }

    @Test static func pulseNeverCrossesPausesOrLongGaps() throws {
        var capture = WorkoutCapture(mode: .indoor, startedAt: start, finishedAt: at(75), recordedSeconds: 60)
        capture.pauses = [WorkoutPause(start: at(10), end: at(20)), WorkoutPause(start: at(15), end: at(25))]
        capture.heartRate = [HeartReading(date: at(26), bpm: 132), HeartReading(date: at(9), bpm: 120),
                             HeartReading(date: at(10), bpm: 199), HeartReading(date: at(22), bpm: 180),
                             HeartReading(date: at(29), bpm: 137), HeartReading(date: at(40), bpm: 144),
                             HeartReading(date: at(41), bpm: .nan), HeartReading(date: at(42), bpm: 300)]
        let replay = try #require(WorkoutReplay(workout: record(capture), capture: capture))
        #expect(replay.pulses.map(\.time) == [9, 11, 14, 25])
        #expect(replay.pulses.map(\.connected) == [false, false, true, false])
        #expect(replay.pulse(at: 8) == nil)
        #expect(replay.pulse(at: 9) == 120)
        #expect(replay.pulse(at: 10) == nil)
        #expect(replay.pulse(at: 11) == 132)
        #expect(replay.pulse(at: 24.5) == nil)
        #expect(replay.pulse(at: 25) == 144)
        #expect(replay.pulse(at: 36) == nil)
    }

    @Test static func routeDoesNotJoinBrokenEvidence() throws {
        var capture = WorkoutCapture(mode: .outdoor, startedAt: start, finishedAt: at(65), recordedSeconds: 60)
        capture.pauses = [WorkoutPause(start: at(5), end: at(10))]
        capture.points = [
            point(0, 0), point(4, 0.0001), point(5, 0.0002, wall: 8), point(6, 0.0003, wall: 11),
            point(7, 0.0004, segment: 1, wall: 12), point(8, .nan, segment: 1, wall: 13),
            point(9, 0.0005, segment: 1, wall: 14), point(29, 0.0006, segment: 1, wall: 34),
            point(30, 0.0007, segment: 1, wall: 35)
        ]
        let replay = try #require(WorkoutReplay(workout: record(capture), capture: capture))
        #expect(replay.fixes.map(\.time) == [0, 4, 6, 7, 9, 29, 30])
        #expect(replay.fixes.map(\.connected) == [false, true, false, false, false, false, true])
        #expect(replay.fix(at: 4)?.meters == 8)
        #expect(replay.fix(at: 5) == nil)
        #expect(replay.fix(at: 14) == nil)
        #expect(replay.fix(at: 60) == nil)
        #expect(replay.showsGPSDistance)
        var edited = record(capture)
        edited.distanceWasEdited = true
        let cleared = try #require(WorkoutReplay(workout: edited, capture: capture))
        #expect(!cleared.showsGPSDistance)
        #expect(cleared.hasRoute)
    }

    @Test static func countdownTakesPriority() {
        var session = ActiveSession(startedAt: start, kind: .walkRun, resumedAt: start)
        var stat = WorkoutLiveStat(value: "123", unit: "bpm", label: "Heart rate")
        let boundary = session.phases[0].seconds
        #expect(stat.prominent(in: session, at: at(boundary - 11))?.value == "123")
        #expect(stat.prominent(in: session, at: at(boundary - 10)) == nil)
        #expect(stat.prominent(in: session, at: at(boundary))?.value == "123")
        #expect(stat.prominent(in: session, at: at(session.totalSeconds)) == nil)
        stat.dimmed = true
        #expect(stat.prominent(in: session, at: start) == nil)
        stat.dimmed = false
        session.resumedAt = nil
        #expect(stat.prominent(in: session, at: start) == nil)
    }

    @Test static func weeklyHistorySeparatesActiveTimeAndCredit() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/New_York"))
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 9, hour: 12)))
        let monday = calendar.startOfDay(for: now)
        let next = try #require(calendar.date(byAdding: .day, value: 7, to: monday))
        func workout(_ date: Date, _ effort: Effort) -> WorkoutRecord {
            WorkoutRecord(date: date, title: "Walk", seconds: 1200, effort: effort)
        }
        let weeks = ActivityWeek.history([workout(monday.addingTimeInterval(-1), .moderate),
                                          workout(monday, .light), workout(now, .vigorous),
                                          workout(next, .moderate)], now: now, calendar: calendar)
        #expect(weeks.count == 12)
        let current = try #require(weeks.last)
        let prior = try #require(weeks.dropLast().last)
        #expect(current.id == monday)
        #expect(current.workouts.map(\.date) == [now, monday])
        #expect(current.minutes == 40)
        #expect(current.activeSeconds == 2400)
        #expect(prior.minutes == 20)
        #expect(monday.timeIntervalSince(prior.id) == 167 * 3600)
        #expect(weeks.dropLast(2).allSatisfy { $0.workouts.isEmpty })
    }
}

@Suite enum ElevationExperienceChecks {
    static let now = Date(timeIntervalSince1970: 1_760_000_000)
    static let steps = [
        WorkoutPhase(id: 0, title: "Warm up", seconds: 120, cue: ""),
        WorkoutPhase(id: 3, title: "Easy jog", seconds: 120, cue: ""),
        WorkoutPhase(id: 9, title: "Walk", seconds: 120, cue: ""),
        WorkoutPhase(id: 11, title: "Easy jog", seconds: 120, cue: ""),
        WorkoutPhase(id: 14, title: "Cool down", seconds: 120, cue: "")
    ]
    static func run(days: Int = 0, meters: Double = 1000, seconds: Double = 600,
                    phases: [WorkoutPhase] = steps) -> WorkoutRecord {
        let plan = TrainingPlan(stage: 2, title: "Walk & jog", reason: "", phases: phases)
        let capture = WorkoutCapture(mode: .outdoor, recordedSeconds: seconds, distanceMeters: meters)
        return WorkoutRecord(date: now.addingTimeInterval(-Double(days) * 86_400), title: "Morning",
                             seconds: seconds, distanceKM: meters / 1000, effort: .moderate,
                             capture: capture, training: TrainingFeedback(stage: 2, plannedSeconds: plan.totalSeconds, plan: plan))
    }

    @Test static func recapCountsOnlyCompleteRepeats() throws {
        var workout = run(seconds: 420)
        workout.seconds = 600 // Edited duration must not extend the recorded climb.
        let partial = try #require(TrainingRecap(workout))
        #expect(partial.completed == 1)
        #expect(partial.total == 2)
        #expect(partial.workSeconds == 180)
        #expect(partial.fraction == 0.7)
        workout.capture?.recordedSeconds = nil
        #expect(TrainingRecap(workout) == nil)
        #expect(TrainingRecap(run())?.fraction == 1)
        #expect(TrainingRecap(run(seconds: 90))?.completed == 0)
    }

    @Test static func hardWalkingGetsItsOwnRecap() throws {
        var phases = steps
        phases[2].intensity = .hard
        let recap = try #require(TrainingRecap(run(seconds: 280, phases: phases)))
        #expect(recap.workSeconds == 40)
        #expect(recap.completed == 0)
        #expect(recap.total == 1)
        #expect(recap.focus == "hard efforts")
    }

    @Test static func coachSettingsSurviveUpdates() throws {
        for json in [#"{"coachVoice":"pedro_es","voice":false}"#,
                     #"{"coachVoice":"pedro_es","voice":false,"focus":"future"}"#] {
            var options = try JSONDecoder().decode(WorkoutOptions.self, from: Data(json.utf8))
            #expect(options.focus == .adaptive)
            #expect(options.selectedCoach == .pedroSpanish)
            #expect(!options.voice)
            options.focus = .breathing
            let data = try JSONEncoder().encode(options)
            let decoded = try JSONDecoder().decode(WorkoutOptions.self, from: data)
            #expect(decoded == options)
        }
    }

    @Test static func coachHonorsContextAndHardEfforts() {
        var hard = steps[1]
        hard.intensity = .hard
        for focus in CoachFocus.allCases {
            #expect(focus.cues(for: hard, adjustment: .increase, mode: .outdoor, uphill: true, recovering: false).isEmpty)
        }
        let adaptive = CoachFocus.adaptive
        #expect(adaptive.cues(for: steps[1], adjustment: .hold, mode: .outdoor, uphill: true, recovering: false) == [.hill])
        #expect(adaptive.cues(for: steps[2], adjustment: .hold, mode: .outdoor, uphill: true, recovering: true) == [.formBreath, .easyReminder])
        #expect(adaptive.cues(for: steps[1], adjustment: .returning, mode: .indoor, uphill: true, recovering: false).contains(.talkTest))
        #expect(!CoachFocus.form.cues(for: steps[2], adjustment: nil, mode: .indoor, uphill: false, recovering: false).contains(.formStrides))
        #expect(CoachFocus.breathing.cues(for: steps[1], adjustment: nil, mode: .indoor, uphill: false, recovering: false).contains(.formBreath))
    }

    @Test static func rangeRequiresExistingRewardsInOrder() throws {
        var vault = RunnerVault()
        let canyon = try #require(MountainRange.canyon.unlock)
        #expect(canyon.activityDays == 9)
        #expect(MountainRange.pine.unlock?.activityDays == 3)
        #expect(MountainRange.glacier.unlock?.activityDays == 21)
        vault.record(canyon)
        #expect(!MountainRange.canyon.available(in: vault))
        for step in RunnerUnlockPath.all.prefix(3) { vault.record(step) }
        #expect(MountainRange.selection("canyon", vault: vault, isDemo: false) == .canyon)
        #expect(MountainRange.selection("glacier", vault: vault, isDemo: false) == .ember)
        #expect(MountainRange.selection("pine", vault: vault, isDemo: true) == .ember)
        #expect(MountainRange.selection("unknown", vault: vault, isDemo: false) == .ember)
        for step in RunnerUnlockPath.all.prefix(7) { vault.record(step) }
        #expect(MountainRange.glacier.available(in: vault))
    }

    @Test static func lightUsesComparableReadingsOnly() {
        let profile = RunnerProfile.fresh
        let first = FitnessResult(date: now.addingTimeInterval(-600), vo2max: 34.4, source: "A")
        var second = FitnessResult(date: now, vo2max: 38.4, source: "A")
        #expect(SummitLight.current([first, second], profile: profile, isDemo: false) == .sunrise)
        second.vo2max = 40
        #expect(SummitLight.current([first, second], profile: profile, isDemo: false) == .aurora)
        #expect(SummitLight.current([first, second], profile: profile, isDemo: true) == .normal)
        #expect(SummitLight.current([second, first], profile: profile, isDemo: false) == .normal)
        second.source = "B"
        #expect(SummitLight.current([first, second], profile: profile, isDemo: false) == .normal)
        #expect(SummitLight.current([first], profile: profile, isDemo: false) == .normal)
    }

    @Test static func historicalSkyCannotUseLaterReadings() {
        let history = [
            FitnessResult(date: now.addingTimeInterval(-120), vo2max: 34.4, source: "A"),
            FitnessResult(date: now.addingTimeInterval(-60), vo2max: 38.4, source: "A"),
            FitnessResult(date: now, vo2max: 40, source: "A")
        ]
        #expect(SummitLight.current(history, profile: .fresh, isDemo: false, through: history[0].id) == .normal)
        #expect(SummitLight.current(history, profile: .fresh, isDemo: false, through: history[1].id) == .sunrise)
        #expect(SummitLight.current(history, profile: .fresh, isDemo: false) == .aurora)
        #expect(SummitLight.current(history, profile: .fresh, isDemo: false, through: UUID()) == .normal)
    }

    @Test static func loweredConfidenceKeepsOrdinarySky() throws {
        var profile = RunnerProfile.fresh
        profile.referenceSex = .male
        let test = FieldTestPerformance(kind: .cooper, age: 35, maleStudyGroup: true, weightKG: 70,
                                        elapsedSeconds: 720, measuredMeters: 2700, lowerConfidence: true)
        let estimate = try #require(test.estimate)
        let first = FitnessResult(date: now.addingTimeInterval(-60), vo2max: 35, source: test.sourceKey)
        let second = FitnessResult(date: now, vo2max: estimate, source: test.sourceKey, fieldTest: test)
        #expect(second.isReliable)
        #expect(SummitLight.current([first, second], profile: profile, isDemo: false) == .normal)
    }

    @Test static func trendsRespectCalendarAndCountEachDayOnce() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let workouts = [run(), run(), run(days: 27, seconds: 800), run(days: 26, seconds: 100),
                        run(days: 28), run(days: 55), run(days: 56), run(days: -1)]
        let windows = TrainingWindows(workouts, now: now, calendar: calendar)
        #expect(windows.recent.days == 2)
        #expect(windows.recent.active == 2100)
        #expect(windows.recent.longest == 800)
        #expect(windows.previous.days == 2)
        #expect(windows.previous.active == 1200)
    }

    @Test static func paceNeedsTwoMatchingPlansPerWindowAndWeightsByDistance() throws {
        let three = [run(days: 34), run(days: 32), run(days: 2)]
        #expect(TrainingWindows(three, now: now).pace == nil)
        let fourth = run(days: 1, meters: 1400)
        let pace = try #require(TrainingWindows(three + [fourth], now: now).pace)
        #expect(pace.count == 4)
        #expect(pace.previous == 0.6)
        #expect(pace.recent == 0.5)
        var invalid = fourth
        invalid.distanceWasEdited = true
        #expect(TrainingWindows(three + [invalid], now: now).pace == nil)
        invalid = fourth
        invalid.capture?.gaps = 1
        #expect(TrainingWindows(three + [invalid], now: now).pace == nil)
        invalid = fourth
        invalid.training?.plan?.phases[1].intensity = .hard
        #expect(TrainingWindows(three + [invalid], now: now).pace == nil)
        invalid = fourth
        invalid.capture?.mode = .indoor
        #expect(TrainingWindows(three + [invalid], now: now).pace == nil)
        #expect(TrainingWindows(three + [run(days: 1, seconds: 599.6)], now: now).pace == nil)
    }

    static func route(_ length: Int = 100, rate: Double = 0.5) -> WorkoutCapture {
        var capture = WorkoutCapture(mode: .outdoor, recordedSeconds: Double(length) * rate, distanceMeters: Double(length))
        for meter in stride(from: 0, through: length, by: 5) {
            let m = Double(meter)
            let date = now.addingTimeInterval((m - Double(length)) * rate)
            let point = RoutePoint(latitude: m / 111_195, longitude: 0, accuracy: 4, date: date,
                                   elapsed: m * rate, segment: 0, phase: "Walk", cumulativeDistanceMeters: m)
            capture.points.append(point)
        }
        return capture
    }
    static func ghost() throws -> RouteGhost {
        try #require(RouteGhost(workout: run(meters: 100, seconds: 50), capture: route()))
    }

    @Test static func ghostComparesActiveClockAtEqualDistance() throws {
        let reference = try ghost()
        #expect(reference.reading(route(30), at: now) == .matching)
        #expect(reference.reading(route(50), at: now) == .gap(0))
        #expect(reference.reading(route(50, rate: 0.4), at: now) == .gap(-5))
        #expect(reference.reading(route(50, rate: 0.6), at: now) == .gap(5))
        #expect(reference.reading(route(105), at: now) == .pastEnd)
        var live = route(50)
        live.points[10].cumulativeDistanceMeters = 48
        live.points[10].latitude = 48 / 111_195
        #expect(reference.reading(live, at: now) == .gap(1))
    }

    @Test static func ghostHidesForCrossingsAndReverseDirection() throws {
        let reference = try ghost()
        var live = route(50)
        live.points[0].longitude = 0.001
        #expect(reference.reading(live, at: now) == .offCourse)
        live = route(50)
        live.points[10].longitude = 0.001
        #expect(reference.reading(live, at: now) == .offCourse)
        live = route(50)
        for index in 5...10 { live.points[index].latitude = Double(45 - (index - 5) * 3) / 111_195 }
        #expect(reference.reading(live, at: now) == .offCourse)
    }

    @Test static func ghostSuspendsForPauseMissingOrWeakFix() throws {
        let reference = try ghost()
        var live = route(50)
        #expect(reference.reading(live, at: now.addingTimeInterval(9)) == .waiting)
        live.pauses = [.init(start: now.addingTimeInterval(-10), end: now)]
        #expect(reference.reading(live, at: now) == .waiting)
        live = route(50)
        live.points[7].accuracy = 55
        #expect(reference.reading(live, at: now) == .waiting)
        live = route(50)
        live.points[10].segment = 1
        #expect(reference.reading(live, at: now) == .waiting)
        #expect(reference.reading(nil, at: now) == .waiting)
    }

    @Test static func ghostStartsFreshAfterPause() throws {
        let reference = try ghost()
        var live = route(80, rate: 0.5)
        for index in 9..<live.points.count { live.points[index].segment = 1 }
        live.pauses = [.init(start: now.addingTimeInterval(-120), end: now.addingTimeInterval(-18))]
        #expect(reference.reading(live, at: now) == .gap(0))
        var saved = route()
        for index in 9..<saved.points.count { saved.points[index].segment = 1 }
        let resumed = try #require(RouteGhost(workout: run(meters: 100, seconds: 50), capture: saved))
        #expect(resumed.reading(route(50), at: now) == .waiting)
        #expect(resumed.reading(route(80), at: now) == .gap(0))
    }

    @Test static func ghostRejectsUnusableReferenceData() {
        var original = run(meters: 100, seconds: 50)
        var track = route()
        original.distanceWasEdited = true
        #expect(RouteGhost(workout: original, capture: track) == nil)
        original.distanceWasEdited = false
        track.points[10].cumulativeDistanceMeters = 1
        #expect(RouteGhost(workout: original, capture: track) == nil)
        track = route()
        track.mode = .indoor
        #expect(RouteGhost(workout: original, capture: track) == nil)
    }

    @Test static func wristUsesOrderAndPausesClock() throws {
        let session = ActiveSession(startedAt: now, kind: .walkRun, plan: run().training?.plan)
        let plan = try #require(session.wristPlan(for: steps[1]))
        #expect(plan.index == 2)
        #expect(plan.count == 5)
        #expect(plan.next == "Walk")
        #expect(session.wristPlan(for: steps[4])?.next == nil)
        var status = WatchLink.Status(phase: "Easy jog", style: .jog, phaseNumber: 3,
                                      phaseSecondsLeft: 110, elapsed: 130, paused: false,
                                      canPause: true, target: nil, haptics: true, sentAt: now)
        let legacy = try #require(WatchLink.encode(.status(status)))
        #expect(WatchLink.decode(legacy) == .status(status))
        let old = status
        status.plan = plan
        #expect(!status.showsSame(as: old))
        let current = try #require(WatchLink.encode(.status(status)))
        #expect(WatchLink.decode(current) == .status(status))
        let later = now.addingTimeInterval(20)
        #expect(plan.fraction(elapsed: status.elapsed(at: later)) == 0.25)
        status.paused = true
        #expect(status.elapsed(at: later) == 130)
        #expect(plan.fraction(elapsed: 1000) == 1)
        #expect(WatchLink.tap(from: old, to: status) == .none)
    }
}

@Suite struct LockScreenClockTests {
    /// The Lock Screen's running clock is Apple's timer text. Pausing must not change how it's written.
    @Test func pausedClockReadsLikeTheRunningOne() {
        func clock(_ elapsed: Double) -> String {
            WorkoutActivityAttributes.ContentState(phase: "Easy jog", paused: true, autoPaused: false, elapsed: elapsed,
                                                   clockStart: .now, clockEnd: .now, distance: "").pausedClock
        }
        #expect(clock(0) == "0:00")
        #expect(clock(22.9) == "0:22")
        #expect(clock(754) == "12:34")
        #expect(clock(3599) == "59:59")
        #expect(clock(3600) == "1:00:00")
        #expect(clock(3900) == "1:05:00")
        #expect(clock(-3) == "0:00")
    }

    /// The Lock Screen shows the distance as the workout screen does, not rounded to whole miles.
    @Test func distanceReadsLikeTheWorkoutScreen() {
        func text(_ meters: Double, _ units: RunUnits) -> String {
            WorkoutDistanceReading(kilometers: meters / 1000, units: units).text
        }
        #expect(text(0, .imperial) == "0.0 mi")
        #expect(text(60, .imperial) == "<0.1 mi")
        #expect(text(2414, .imperial) == "1.5 mi")
        #expect(text(2414, .metric) == "2.4 km")
    }
}
