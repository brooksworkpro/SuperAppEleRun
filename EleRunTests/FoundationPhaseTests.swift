import Foundation
import Testing
@testable import EleRun

@Suite enum FoundationPhaseTests {
    static let start = Date(timeIntervalSince1970: 1_780_000_000)
    static func at(_ seconds: Double) -> Date { start.addingTimeInterval(seconds) }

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
}
