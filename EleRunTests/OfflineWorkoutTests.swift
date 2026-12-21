import Foundation
import Testing
@testable import EleRun

@Suite enum OfflineWorkoutTests {
    static let start = Date(timeIntervalSince1970: 1_780_000_000)
    static func at(_ seconds: Double) -> Date { start.addingTimeInterval(seconds) }
    static func plan(quick: Bool = false) -> OfflinePlan {
        let first = OfflinePlan.Step(title: "Walk", seconds: 60, style: .walk)
        return OfflinePlan(id: UUID(), owner: quick ? nil : UUID(), created: start, title: "Walk",
            steps: quick ? [first] : [first, .init(title: "Jog", seconds: 30, style: .jog)],
            original: quick ? Data() : Data([1]), outdoor: true, walking: true, autoPause: true,
            haptics: false, imperial: false, priorGain: 42, volume: 1, clips: ["walk": Data([1,2])])
    }

    @Test static func reviewedPlanIsShortLivedAndUsesHalfOpenIntervals() {
        let p = plan()
        #expect(!p.isUsable(at: at(-1)))
        #expect(p.isUsable(at: at(86_400)))
        #expect(!p.isUsable(at: at(86_401)))
        #expect(p.phase(at: 59)?.left == 1)
        #expect(p.phase(at: 60)?.index == 1)
        #expect(p.phase(at: 90) == nil && p.phase(at: .nan) == nil)
        #expect(plan(quick: true).quickStart)
        #expect(plan(quick: true).owner == nil)
    }

    @Test static func pauseIsIdempotentAndSurvivesCheckpoint() throws {
        var clock = OfflineClock(started: start)
        clock.pause(at: at(10), automatic: false)
        clock.pause(at: at(12), automatic: true)
        #expect(clock.elapsed(at: at(80)) == 10 && clock.current?.automatic == false)
        let data = try JSONEncoder().encode(clock)
        var restored = try JSONDecoder().decode(OfflineClock.self, from: data)
        restored.resume(at: at(90))
        restored.resume(at: at(100))
        #expect(restored.valid(through: at(110)))
        #expect(restored.elapsed(at: at(110)) == 30)
        #expect(restored.breaks.count == 1)
    }

    @Test static func manualPausesNeverResumeFromMovement() {
        var clock = OfflineClock(started: start)
        var motion = WristMotion()
        clock.pause(at: at(15), automatic: false)
        for t in 16...32 { #expect(motion.observe(speed: 2, at: at(Double(t)), clock: clock) == nil) }
    }

    @Test static func automaticChangesNeedContinuousReliableFixes() {
        var clock = OfflineClock(started: start)
        var motion = WristMotion()
        for t in 0...14 { #expect(motion.observe(speed: 0, at: at(Double(t)), clock: clock) == nil) }
        #expect(motion.observe(speed: 0, at: at(15), clock: clock) == .pause)
        clock.pause(at: at(15), automatic: true)
        #expect(motion.observe(speed: 2, at: at(16), clock: clock) == nil)
        #expect(motion.observe(speed: nil, at: at(17), clock: clock) == nil)
        #expect(motion.observe(speed: 2, at: at(20), clock: clock) == nil)
        #expect(motion.observe(speed: 2, at: at(23), clock: clock) == .resume)
    }

    @Test static func savedTransferRetainsItsIDAndDropsAudio() throws {
        let p = plan()
        var run = OfflineRecording(plan: p, start: start)
        run.through = at(75)
        run.readings = [.init(date: at(20), bpm: 132)]
        let copy = try JSONDecoder().decode(OfflineRecording.self, from: JSONEncoder().encode(run))
        #expect(copy.valid(at: at(80)))
        #expect(copy.plan.id == p.id && copy.plan.owner == p.owner && copy.plan.original == p.original)
        #expect(copy.plan.clips.isEmpty)
        #expect(copy.elapsed == 75)
        #expect(copy.expedition?.remainingMeters == 21)
        #expect(copy.expedition?.state == .saved)
    }

    @Test static func invalidTransfersDoNotQualifyForImport() {
        var run = OfflineRecording(plan: plan(), start: start)
        #expect(!run.valid(at: start))
        run.through = at(40)
        run.readings = [.init(date: at(2), bpm: 400)]
        #expect(!run.valid(at: at(40)))
        run.readings = []
        run.clock.pause(at: at(25), automatic: true)
        #expect(!run.valid(at: at(40)))
        run.clock.resume(at: at(40))
        #expect(run.valid(at: at(40)))
        run.points = [RoutePoint(latitude: 91, longitude: 3, accuracy: 4, date: at(1), elapsed: 1, segment: 0,
                                 phase: "Walk", cumulativeDistanceMeters: 0)]
        #expect(!run.valid(at: at(40)))
    }
}
