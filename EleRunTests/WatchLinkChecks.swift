import Foundation
import Testing
@testable import EleRun

/// In-memory tests for the Apple Watch link: the message format, the heart rate
/// source order, wrist taps and what happens when the watch doesn't start or drops.
/// Real mirroring needs a paired watch (TestFlight).
@MainActor
@Suite("Apple Watch link")
enum WatchLinkChecks {
    private static let start = Date(timeIntervalSinceReferenceDate: 820_000_000)

    private static func status(_ phase: String = "Hard effort", style: WatchLink.Style = .hard, number: Int = 3,
                               left: Double? = 95, elapsed: Double = 600, paused: Bool = false,
                               target: WatchLink.Target? = .init(lower: 156, upper: 174), haptics: Bool = true,
                               at seconds: Double = 0) -> WatchLink.Status {
        .init(phase: phase, style: style, phaseNumber: number, phaseSecondsLeft: left, elapsed: elapsed,
              paused: paused, canPause: true, target: target, haptics: haptics,
              sentAt: start.addingTimeInterval(seconds))
    }

    /// Every message survives the trip unchanged; readings keep their exact time and bpm (no
    /// rounding, none added or dropped); another version or anything malformed is ignored.
    @Test static func messageFormat() throws {
        let readings = [WatchLink.Reading(date: start.addingTimeInterval(1.25), bpm: 141.5),
                        WatchLink.Reading(date: start.addingTimeInterval(6.75), bpm: 143)]
        let messages: [WatchLink.Message] = [.status(status()), .status(status(target: nil)),
                                             .status(status("One-mile walk", style: .walk, number: 0, left: nil)),
                                             .end, .heartRate(readings), .setPaused(true), .setPaused(false)]
        for message in messages {
            let data = try #require(WatchLink.encode(message), "Encodes \(message)")
            #expect(WatchLink.decode(data) == message, "Round trip: \(message)")
            #expect(data.count < 1024, "Small enough to send every few seconds: \(data.count) bytes")
        }
        if case .heartRate(let decoded)? = WatchLink.encode(.heartRate(readings)).flatMap(WatchLink.decode) {
            #expect(decoded == readings, "Readings arrive exactly as measured")
        } else { Issue.record("Heart rate message") }

        let data = try #require(WatchLink.encode(.end))
        var object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any], "JSON")
        #expect(object["version"] as? Int == WatchLink.version, "Versioned")
        object["version"] = WatchLink.version + 1
        let newer = try? JSONSerialization.data(withJSONObject: object)
        #expect(newer.flatMap(WatchLink.decode) == nil, "Another version is ignored")
        #expect(WatchLink.decode(Data("not a message".utf8)) == nil, "Malformed data is ignored")
        #expect(WatchLink.decode(Data(#"{"version":1,"message":{"unknown":{}}}"#.utf8)) == nil, "Unknown kinds are ignored")
    }

    @Test static func lostFirstScreenRecoversTheCurrentPhaseWithoutASecondWorkout() throws {
        let now = start.addingTimeInterval(4)
        var screen = WatchLink.Screen(startedAt: start)
        #expect(screen.request(at: start.addingTimeInterval(3)) == nil)
        let initial = screen.request(at: now)
        let request = try #require(initial)
        #expect(request == .requestStatus(nil))
        var current = status("Jog", style: .jog, left: 45, elapsed: 120, at: 4)
        current.linkID = UUID()
        current.plan = .init(index: 2, count: 5, total: 600, next: "Walk")
        let data = try #require(WatchLink.encode(request))
        let reply = try #require(WatchLink.screenReply(to: data, latest: current, ended: nil, now: now))
        guard case .status(let fresh)? = WatchLink.decode(reply) else {
            Issue.record("No live screen returned")
            return
        }
        #expect(screen.accept(fresh, backup: true, at: now) == WatchLink.Tap.none)
        #expect(screen.status?.plan?.next == "Walk")
        #expect(screen.status?.secondsLeft(at: now.addingTimeInterval(2)) == 43)
        #expect(!screen.canControl(at: now))
        #expect(screen.request(at: now.addingTimeInterval(9)) == nil)
        #expect(screen.request(at: now.addingTimeInterval(10)) == .requestStatus(current.linkID))
        // A duplicate on the real mirror restores wrist controls, without another tap.
        #expect(screen.accept(fresh, backup: false, at: now.addingTimeInterval(10)) == WatchLink.Tap.none)
        #expect(screen.canControl(at: now.addingTimeInterval(10)))
    }

    @Test static func healthyScreensDoNotPollAndSilenceHidesStaleControls() {
        var screen = WatchLink.Screen(startedAt: start)
        var live = status()
        live.linkID = UUID()
        for t in stride(from: 0, through: 60, by: 10) {
            let date = start.addingTimeInterval(Double(t))
            live.sentAt = date
            #expect(screen.accept(live, backup: false, at: date) != nil)
            #expect(screen.request(at: date.addingTimeInterval(9)) == nil)
            #expect(screen.canControl(at: date.addingTimeInterval(9)))
        }
        let stale = live.sentAt.addingTimeInterval(20)
        #expect(screen.isStale(at: stale))
        #expect(!screen.canControl(at: stale))
        #expect(screen.request(at: stale) == .requestStatus(live.linkID))
        #expect(screen.nextCheck(at: stale) == WatchLink.statusInterval)
        #expect(screen.request(at: stale.addingTimeInterval(2), manual: true) == nil)
        #expect(screen.request(at: stale.addingTimeInterval(3), manual: true) != nil)
        #expect(!screen.outOfReach(at: stale))
        #expect(screen.outOfReach(at: live.sentAt.addingTimeInterval(61)))
    }

    @Test static func lateResponsesCannotRewindResumeOrRepeatAWristTap() {
        var screen = WatchLink.Screen(startedAt: start)
        var first = status()
        first.linkID = UUID()
        _ = screen.accept(first, backup: false, at: start)
        var next = status("Walk", style: .walk, number: 4, paused: true, at: 5)
        next.linkID = first.linkID
        #expect(screen.accept(next, backup: true, at: next.sentAt) == .hardEffort)
        #expect(screen.accept(first, backup: false, at: next.sentAt) == nil)
        #expect(screen.accept(next, backup: true, at: next.sentAt) == nil)
        var different = status(at: 6)
        different.linkID = UUID()
        #expect(screen.accept(different, backup: true, at: different.sentAt) == nil)
        #expect(screen.status == next)
        #expect(screen.receivedAt == next.sentAt)
        #expect(screen.accept(next, backup: false, at: next.sentAt) == WatchLink.Tap.none)
        #expect(screen.status?.paused == true)
    }

    @Test static func backupIsReadOnlyAndEndsOnlyTheMatchingWatchSession() throws {
        let id = UUID()
        var live = status()
        live.linkID = id
        let request = try #require(WatchLink.encode(.requestStatus(id)))
        let unknown = try #require(WatchLink.encode(.requestStatus(nil)))
        let old = try #require(WatchLink.encode(.requestStatus(UUID())))
        #expect(WatchLink.screenReply(to: request, latest: live, ended: nil, now: start.addingTimeInterval(21)) == nil)
        #expect(WatchLink.screenReply(to: old, latest: live, ended: nil, now: start) == nil)
        #expect(WatchLink.screenReply(to: unknown, latest: nil, ended: id, now: start) == nil)
        #expect(WatchLink.screenReply(to: old, latest: nil, ended: id, now: start) == nil)
        #expect(WatchLink.screenReply(to: request, latest: nil, ended: id, now: start).flatMap(WatchLink.decode) == .end)
        for message in [WatchLink.Message.setPaused(true), .end, .heartRate([]), .status(live)] {
            let data = try #require(WatchLink.encode(message))
            #expect(WatchLink.screenReply(to: data, latest: live, ended: nil, now: start) == nil)
        }
    }

    /// EleRun closed on iPhone during a workout and opened again: the same watch session, a new link.
    /// The iPhone's answer reaches the watch on WatchConnectivity's own queue, never the main one.
    @Test @MainActor static func answersFromABackgroundQueueReachTheMainActor() async throws {
        let end = try #require(WatchLink.encode(.end))
        let message = await withCheckedContinuation { continuation in
            let answer = WatchLink.answer { continuation.resume(returning: $0) }
            DispatchQueue.global().async { answer(Data()); answer(end) }
        }
        #expect(message == .end, "An unreadable answer is ignored")
    }

    @Test static func aReopenedIPhoneTakesOverTheScreen() {
        var screen = WatchLink.Screen(startedAt: start)
        var before = status()
        before.linkID = UUID()
        _ = screen.accept(before, backup: false, at: start)
        var after = status("Walk", style: .walk, number: 4, at: 90)
        after.linkID = UUID()
        #expect(screen.accept(after, backup: true, at: after.sentAt) == nil, "A backup reply can't change the link")
        #expect(screen.accept(after, backup: false, at: after.sentAt) == WatchLink.Tap.none)
        #expect(screen.status == after && screen.canControl(at: after.sentAt))
        before.sentAt = after.sentAt.addingTimeInterval(-1)
        #expect(screen.accept(before, backup: false, at: after.sentAt) == nil, "The old link can't come back")
    }

    /// The workout was finished on iPhone after EleRun reopened: the watch session it left behind ends.
    @Test static func anIPhoneWithoutAWorkoutEndsAnOldWatchSession() throws {
        let old = try #require(WatchLink.encode(.requestStatus(UUID())))
        let first = try #require(WatchLink.encode(.requestStatus(nil)))
        var live = status()
        live.linkID = UUID()
        #expect(WatchLink.screenReply(to: old, latest: nil, ended: nil, idle: true, now: start).flatMap(WatchLink.decode) == .end)
        #expect(WatchLink.screenReply(to: old, latest: nil, ended: nil, idle: false, now: start) == nil, "Paused after reopening")
        #expect(WatchLink.screenReply(to: old, latest: live, ended: nil, idle: true, now: start) == nil, "A fitness check is running")
        #expect(WatchLink.screenReply(to: first, latest: nil, ended: nil, idle: true, now: start) == nil, "A session still starting")
    }

    @Test static func priorPhonesStillDriveTheWatchAndLateFirstScreensAreIgnored() {
        var screen = WatchLink.Screen(startedAt: start)
        let oldFormat = status()
        #expect(screen.accept(oldFormat, backup: false, at: start.addingTimeInterval(24)) == nil)
        #expect(screen.accept(oldFormat, backup: true, at: start) == nil)
        #expect(screen.accept(oldFormat, backup: false, at: start) == WatchLink.Tap.none)
        #expect(screen.canControl(at: start))
    }

    /// The watch counts on from the last status; pauses and Done hold still; time left stops at 0.
    @Test static func statusClocks() {
        let running = status(left: 95, elapsed: 600)
        #expect(running.secondsLeft(at: start.addingTimeInterval(5)) == 90, "Time left counts down")
        #expect(running.elapsed(at: start.addingTimeInterval(5)) == 605, "Elapsed counts up")
        #expect(running.secondsLeft(at: start.addingTimeInterval(200)) == 0, "Time left stops at 0")
        let paused = status(left: 95, elapsed: 600, paused: true)
        #expect(paused.secondsLeft(at: start.addingTimeInterval(30)) == 95 && paused.elapsed(at: start.addingTimeInterval(30)) == 600,
                     "Paused: clocks hold")
        let mile = status("Walk", style: .walk, number: 0, left: nil, elapsed: 120)
        #expect(mile.secondsLeft(at: start.addingTimeInterval(3)) == nil && mile.elapsed(at: start.addingTimeInterval(3)) == 123,
                     "One-mile checks: no countdown")
        #expect(status(style: .done, left: nil, elapsed: 1500).elapsed(at: start.addingTimeInterval(60)) == 1500, "Done holds")
        #expect(running.showsSame(as: status(left: 80, elapsed: 615, at: 15)), "Clocks alone don't count as a change")
        #expect(!running.showsSame(as: status(paused: true)), "Pausing is a change")
        #expect(!running.showsSame(as: status(target: nil)), "Hiding the target is a change")
    }

    /// A tap at every phase switch, a stronger one when a hard effort starts or ends, none with
    /// haptics off, none for the first status, and none for a switch missed while disconnected.
    @Test static func wristTaps() {
        let walk = status("Walk", style: .walk, number: 1, target: nil)
        let jog = status("Jog", style: .jog, number: 2, target: nil, at: 1)
        let hard = status(number: 3, at: 2)
        let easy = status("Easy jog", style: .jog, number: 4, target: nil, at: 3)
        #expect(WatchLink.tap(from: nil, to: walk) == .none, "First status: no tap")
        #expect(WatchLink.tap(from: walk, to: status("Walk", style: .walk, number: 1, target: nil, at: 1)) == .none, "Same phase: no tap")
        #expect(WatchLink.tap(from: walk, to: jog) == .phase, "Phase switch")
        #expect(WatchLink.tap(from: jog, to: hard) == .hardEffort, "Hard effort starts")
        #expect(WatchLink.tap(from: hard, to: easy) == .hardEffort, "Hard effort ends")
        #expect(WatchLink.tap(from: hard, to: status(style: .done, number: -1, left: nil, at: 3)) == .hardEffort, "Last effort ends")
        #expect(WatchLink.tap(from: walk, to: status("Jog", style: .jog, number: 2, target: nil, haptics: false, at: 1)) == .none,
                     "Haptics off: no taps")
        #expect(WatchLink.tap(from: walk, to: status("Jog", style: .jog, number: 2, target: nil, at: 40)) == .none,
                     "No tap for a switch missed while disconnected")
    }

    /// Apple Watch, then AirPods Pro 3, Powerbeats Pro 2 or a strap (iOS 26+), then the
    /// after-the-run Apple Health lookup.
    @Test static func sourceOrder() {
        #expect(LiveHeartRate.sourceOrder == [.watch, .sensor, .healthLookup], "Source order")
        #expect(LiveHeartRate.liveSource(watchConnected: true, sensorSession: true) == .watch, "Watch first")
        #expect(LiveHeartRate.liveSource(watchConnected: false, sensorSession: true) == .sensor, "Then a sensor")
        #expect(LiveHeartRate.liveSource(watchConnected: false, sensorSession: false) == .healthLookup, "Then the lookup")
        #expect(LiveHeartRate.liveSource(watchConnected: true, sensorSession: false) == .watch, "Watch without a sensor")
    }

    /// Fitness checks take the finish heart rate from the best live source with a reading
    /// within 15 seconds of the finish.
    @Test static func finishReadingFromBestSource() {
        let finish = start.addingTimeInterval(900)
        func at(_ offset: Double, _ bpm: Double = 130) -> HeartReading { HeartReading(date: finish.addingTimeInterval(offset), bpm: bpm) }
        let both = LiveHeartRate.finishReading(watch: [at(-9, 128)], sensor: [at(1, 131)], finish: finish)
        #expect(both == .init(reading: at(-9, 128), source: .watch), "The watch wins even when a sensor reading is closer")
        #expect(both?.sourceTitle == "Apple Watch", "Labeled with its source")
        let sensorOnly = LiveHeartRate.finishReading(watch: [at(-40)], sensor: [at(2, 133)], finish: finish)
        #expect(sensorOnly == .init(reading: at(2, 133), source: .sensor), "A sensor when the watch has none within 15 s")
        #expect(sensorOnly?.sourceTitle == "Live heart rate", "Sensor label as before")
        #expect(LiveHeartRate.finishReading(watch: [at(-30)], sensor: [at(20)], finish: finish) == nil,
                     "Neither: the Apple Health lookup and manual entry, as before")
    }

    /// The watch not starting within 10 seconds, or dropping, switches to the iPhone's own
    /// sources with a short note and one more try. Nothing ever pauses or ends the iPhone workout.
    @Test static func fallbackAndReconnect() {
        var policy = WatchLinkPolicy()
        #expect(policy.handle(.end) == [] && policy.state == .idle, "Nothing to end")
        #expect(policy.handle(.begin) == [.startWatchApp] && policy.state == .starting, "Start the watch app; the iPhone session waits")
        #expect(policy.status == nil, "No note while starting")
        #expect(policy.handle(.connected) == [.useWatch] && policy.status == nil, "Connected: the watch is the source")
        #expect(policy.handle(.timedOut) == [] && policy.state == .connected, "A late timer changes nothing")
        #expect(policy.handle(.dropped) == [.useIPhoneSources, .startWatchApp], "Dropped: iPhone sources, one more try")
        #expect(policy.status == WatchLinkPolicy.disconnected, "Short note")
        #expect(policy.handle(.timedOut) == [] && policy.state == .fallback, "Only one try")
        #expect(policy.handle(.dropped) == [] && policy.handle(.timedOut) == [], "No more tries")
        #expect(policy.handle(.connected) == [.useWatch] && policy.status == nil, "The watch comes back on its own")
        #expect(policy.handle(.end) == [.endWatch] && policy.state == .idle && policy.status == nil, "End from iPhone")

        var slow = WatchLinkPolicy()
        _ = slow.handle(.begin)
        #expect(slow.handle(.timedOut) == [.useIPhoneSources, .startWatchApp], "Not started in 10 s: iPhone sources, one more try")
        #expect(slow.status == WatchLinkPolicy.notStarted, "Short note")
        #expect(slow.handle(.connected) == [.useWatch], "The retry connects")
        #expect(WatchLinkPolicy.startTimeout == 10, "10 seconds")

        // Any sequence of events: at most one watch start per failure, and no other actions.
        let events: [WatchLinkPolicy.Event] = [.timedOut, .dropped, .connected]
        var generator = SystemRandomNumberGenerator()
        for _ in 0..<500 {
            var policy = WatchLinkPolicy()
            var starts = policy.handle(.begin).filter { $0 == .startWatchApp }.count
            var failures = 0
            for _ in 0..<20 {
                let event = events.randomElement(using: &generator)!
                let wasWaiting = policy.waitsForWatch, wasConnected = policy.state == .connected
                let actions = policy.handle(event)
                if event != .connected, wasWaiting || wasConnected { failures += 1 }
                starts += actions.filter { $0 == .startWatchApp }.count
                #expect(actions.allSatisfy { [.startWatchApp, .useWatch, .useIPhoneSources].contains($0) },
                             "Only source changes while the workout runs")
            }
            #expect(starts <= 1 + failures, "One try per failure")
            #expect(policy.handle(.end).allSatisfy { $0 == .endWatch }, "Ending only ends the watch")
        }
    }
}
