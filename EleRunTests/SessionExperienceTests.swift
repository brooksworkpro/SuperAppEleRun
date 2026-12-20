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
