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

    @Test static func theWatchRatingTravelsAndOlderRecordingsStillOpen() throws {
        var run = OfflineRecording(plan: plan(), start: start)
        run.through = at(75)
        run.feeling = .hard
        let data = try JSONEncoder().encode(run)
        #expect(try JSONDecoder().decode(OfflineRecording.self, from: data).feeling == .hard)
        var fields = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(fields.removeValue(forKey: "feeling") != nil)
        let older = try JSONDecoder().decode(OfflineRecording.self, from: JSONSerialization.data(withJSONObject: fields))
        #expect(older.feeling == nil && older.valid(at: at(80)))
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

    @Test static func planFileAndPermissionMayArriveInEitherOrder() {
        let p = plan()
        #expect(!p.allowed(expectedID: "", pairedOwner: p.owner, consumed: nil))
        #expect(!p.cancelled(through: at(-1)))
        #expect(p.allowed(expectedID: p.id.uuidString, pairedOwner: p.owner, consumed: nil))
        #expect(!p.allowed(expectedID: p.id.uuidString, pairedOwner: UUID(), consumed: nil))
        #expect(!p.allowed(expectedID: p.id.uuidString, pairedOwner: p.owner, consumed: p.id.uuidString))
        #expect(p.cancelled(through: start))
        #expect(p.cancelled(through: at(1)))
        #expect(plan(quick: true).allowed(expectedID: nil, pairedOwner: nil, consumed: nil))
    }

    @Test static func retriesCannotRecreateDeletedWorkoutsOrReplaceExistingOnes() {
        let p = plan()
        #expect(p.importAction(pairedOwner: p.owner, accepted: false, existing: false, sameStart: false) == .save)
        #expect(p.importAction(pairedOwner: p.owner, accepted: false, existing: true, sameStart: true) == .confirmSaved)
        #expect(p.importAction(pairedOwner: p.owner, accepted: true, existing: false, sameStart: false) == .acknowledge)
        #expect(p.importAction(pairedOwner: p.owner, accepted: false, existing: true, sameStart: false) == .reject)
        #expect(p.importAction(pairedOwner: UUID(), accepted: true, existing: true, sameStart: true) == .reject)
        #expect(plan(quick: true).importAction(pairedOwner: nil, accepted: false, existing: false, sameStart: false) == .reject)
    }

    @Test static func sendOnlyToTheOriginalPhoneProfile() {
        let p = plan()
        let filename = OfflineRecording(plan: p, start: start).savedFilename
        #expect(OfflineRecording.deliveryID(filename, to: p.owner) == p.id)
        #expect(OfflineRecording.deliveryID(filename, to: nil) == nil)
        #expect(OfflineRecording.deliveryID(filename, to: UUID()) == nil)
        #expect(OfflineRecording.deliveryID(filename + ".copy", to: p.owner) == nil)
        let local = OfflineRecording(plan: plan(quick: true), start: start).savedFilename
        #expect(local.hasSuffix(".local"))
        #expect(OfflineRecording.deliveryID(local, to: p.owner) == nil)
    }

    /// iOS deletes the watch app's folder with the app, so a reinstalled one is told everything again.
    @Test @MainActor static func reinstalledWatchAppGetsANewMark() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let first = try #require(WatchWorkoutLink.installMark(in: folder))
        #expect(WatchWorkoutLink.installMark(in: folder) == first)
        try FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        #expect(try #require(WatchWorkoutLink.installMark(in: folder)) != first)
        #expect(WatchWorkoutLink.installMark(in: nil) == nil)
    }
}
