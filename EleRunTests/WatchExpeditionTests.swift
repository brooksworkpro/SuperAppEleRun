import Foundation
import Testing
@testable import EleRun

@Suite enum WatchExpeditionTests {
    private static let now = Date(timeIntervalSince1970: 1_780_000_000)

    private static func capture(_ gain: Double, coverage: Double = 10_000, gaps: Int = 0) -> WorkoutCapture {
        WorkoutCapture(mode: .outdoor, recordedSeconds: 3600, distanceMeters: 10_000,
                       elevationTotals: .init(ascentMeters: gain, observedDistanceMeters: coverage), gaps: gaps)
    }

    private static func history(_ total: Double, demo: Bool = false) -> ExpeditionProgress {
        let run = WorkoutRecord(date: now, title: "Private run", seconds: 3600, distanceKM: 10,
                                effort: .moderate, capture: capture(total))
        return ExpeditionProgress(workouts: [run], now: now, isDemo: demo)
    }

    private static func status(_ expedition: WatchLink.Expedition?) -> WatchLink.Status {
        .init(phase: "Jog", style: .jog, phaseNumber: 2, phaseSecondsLeft: 50, elapsed: 90,
              paused: false, canPause: true, target: nil, haptics: true, sentAt: now,
              plan: .init(index: 2, count: 4, total: 360, next: "Walk"), expedition: expedition)
    }

    @Test static func liveProgressAddsToSavedElevationWithoutGrantingCredit() throws {
        let saved = history(40)
        let live = try #require(saved.wristExpedition(capture: capture(10), units: .metric))
        #expect(live.peak == .primrose)
        #expect(live.headline == "13 m to go")
        #expect(live.detail == "Est. gain 10 m")
        #expect(abs(live.fraction - 50.0 / 63) < 1e-10)
        #expect(saved.total == 40 && saved.reached.isEmpty)
        let imperial = try #require(saved.wristExpedition(capture: capture(10), units: .imperial))
        #expect(imperial.headline == "43 ft to go")
        #expect(imperial.fraction == live.fraction)
    }

    @Test static func aCrossingIsProvisionalUntilSaved() throws {
        let saved = history(62.75)
        let near = try #require(saved.wristExpedition(capture: capture(0.24), units: .imperial))
        #expect(near.headline == "<1 ft to go")
        #expect(near.state == .estimate && near.fraction < 1)
        let flag = try #require(saved.wristExpedition(capture: capture(0.25), units: .metric))
        #expect(flag.state == .pending && flag.fraction == 1)
        let multiple = try #require(saved.wristExpedition(capture: capture(1200), units: .metric))
        #expect(multiple.peak == .wyddfa && multiple.state == .pending)
        #expect(saved.next == .primrose)
        let last = history(8848).wristExpedition(capture: capture(1), units: .metric)
        #expect(last?.state == .pending)
        let complete = history(8849).wristExpedition(capture: capture(5), units: .metric)
        #expect(complete?.state == .complete && complete?.peak == .everest)
    }

    @Test static func unusableReadingsFallBackToSavedTotals() throws {
        let saved = history(20)
        for bad in [capture(50, gaps: 1), capture(50, coverage: 7999), capture(-50),
                    capture(.infinity), capture(.nan), capture(12_000), WorkoutCapture(mode: .outdoor)] {
            let value = try #require(saved.wristExpedition(capture: bad, units: .metric))
            #expect(value.state == .saved && value.liveGain == nil)
            #expect(value.headline == "43 m to go")
        }
        let zero = saved.wristExpedition(capture: capture(0, coverage: 8000), units: .metric)
        #expect(zero?.state == .estimate && zero?.liveGain == 0)
        #expect(saved.wristExpedition(capture: nil, units: .metric) == nil)
        #expect(saved.wristExpedition(capture: .init(mode: .indoor), units: .metric) == nil)
        #expect(history(30, demo: true).wristExpedition(capture: capture(80), units: .metric) == nil)
    }

    @Test static func ordinaryGainWaitsForTheNextStatusAndNeverAddsATap() {
        let saved = history(50)
        let first = status(saved.wristExpedition(capture: capture(1), units: .metric))
        let next = status(saved.wristExpedition(capture: capture(8), units: .metric))
        let flag = status(saved.wristExpedition(capture: capture(13), units: .metric))
        let gap = status(saved.wristExpedition(capture: capture(16, gaps: 1), units: .metric))
        #expect(first.showsSame(as: next))
        #expect(!next.showsSame(as: flag))
        #expect(!next.showsSame(as: gap))
        #expect(!first.showsSame(as: status(nil)))
        #expect(WatchLink.tap(from: first, to: flag) == .none)
    }

    @Test static func noStaleOrInapplicableExpeditions() {
        var value = status(history(40).wristExpedition(capture: capture(10), units: .metric))
        #expect(value.visibleExpedition(at: now, receivedAt: nil) == nil)
        #expect(value.visibleExpedition(at: now.addingTimeInterval(20), receivedAt: now) != nil)
        #expect(value.visibleExpedition(at: now.addingTimeInterval(26), receivedAt: now) == nil)
        #expect(value.visibleExpedition(at: now.addingTimeInterval(30), receivedAt: now.addingTimeInterval(30)) == nil)
        value.paused = true
        #expect(value.visibleExpedition(at: now, receivedAt: now) != nil)
        value.paused = false
        value.phaseSecondsLeft = 1
        #expect(value.visibleExpedition(at: now.addingTimeInterval(2), receivedAt: now) == nil)
        value.phaseSecondsLeft = 10
        value.canPause = false
        #expect(value.visibleExpedition(at: now, receivedAt: now) == nil)
        value.canPause = true
        value.style = .done
        #expect(value.visibleExpedition(at: now, receivedAt: now) == nil)
    }

    @Test static func versionOneKeepsWorkingWithAndWithoutAnExpedition() throws {
        let message = WatchLink.Message.status(status(history(40).wristExpedition(capture: capture(10), units: .metric)))
        let data = try #require(WatchLink.encode(message))
        #expect(data.count < 1024)
        #expect(WatchLink.decode(data) == message)
        let text = String(decoding: data, as: UTF8.self)
        #expect(!text.contains("Private run") && !text.contains("route") && !text.contains("latitude"))
        let previous = WatchLink.Message.status(status(nil))
        let oldData = try #require(WatchLink.encode(previous))
        #expect(!String(decoding: oldData, as: UTF8.self).contains("expedition"))
        #expect(WatchLink.decode(oldData) == previous)
        let unknown = status(.init(summit: 9999, remainingMeters: 99, liveGain: nil, imperial: false))
        let unknownData = try #require(WatchLink.encode(.status(unknown)))
        #expect(WatchLink.decode(unknownData) == .status(unknown))
        #expect(unknown.visibleExpedition(at: now, receivedAt: now) == nil)
    }
}
