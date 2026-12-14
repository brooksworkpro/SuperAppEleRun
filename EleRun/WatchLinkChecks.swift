#if DEBUG
import Foundation

/// Explicit, in-memory checks for the Apple Watch link: the message format, the heart rate
/// source order, wrist taps and what happens when the watch doesn't start or drops. DEBUG only;
/// never run at startup. Real mirroring needs a paired watch (TestFlight).
@MainActor
enum WatchLinkChecks {
    static func run() {
        messageFormat()
        statusClocks()
        wristTaps()
        sourceOrder()
        finishReadingFromBestSource()
        fallbackAndReconnect()
        print("WatchLinkChecks passed")
    }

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
    private static func messageFormat() {
        let readings = [WatchLink.Reading(date: start.addingTimeInterval(1.25), bpm: 141.5),
                        WatchLink.Reading(date: start.addingTimeInterval(6.75), bpm: 143)]
        let messages: [WatchLink.Message] = [.status(status()), .status(status(target: nil)),
                                             .status(status("One-mile walk", style: .walk, number: 0, left: nil)),
                                             .end, .heartRate(readings), .setPaused(true), .setPaused(false)]
        for message in messages {
            guard let data = WatchLink.encode(message) else { preconditionFailure("Encodes \(message)") }
            precondition(WatchLink.decode(data) == message, "Round trip: \(message)")
            precondition(data.count < 1024, "Small enough to send every few seconds: \(data.count) bytes")
        }
        if case .heartRate(let decoded)? = WatchLink.encode(.heartRate(readings)).flatMap(WatchLink.decode) {
            precondition(decoded == readings, "Readings arrive exactly as measured")
        } else { preconditionFailure("Heart rate message") }

        guard let data = WatchLink.encode(.end),
              var object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { preconditionFailure("JSON") }
        precondition(object["version"] as? Int == WatchLink.version, "Versioned")
        object["version"] = WatchLink.version + 1
        let newer = try? JSONSerialization.data(withJSONObject: object)
        precondition(newer.flatMap(WatchLink.decode) == nil, "Another version is ignored")
        precondition(WatchLink.decode(Data("not a message".utf8)) == nil, "Malformed data is ignored")
        precondition(WatchLink.decode(Data(#"{"version":1,"message":{"unknown":{}}}"#.utf8)) == nil, "Unknown kinds are ignored")
    }

    /// The watch counts on from the last status; pauses and Done hold still; time left stops at 0.
    private static func statusClocks() {
        let running = status(left: 95, elapsed: 600)
        precondition(running.secondsLeft(at: start.addingTimeInterval(5)) == 90, "Time left counts down")
        precondition(running.elapsed(at: start.addingTimeInterval(5)) == 605, "Elapsed counts up")
        precondition(running.secondsLeft(at: start.addingTimeInterval(200)) == 0, "Time left stops at 0")
        let paused = status(left: 95, elapsed: 600, paused: true)
        precondition(paused.secondsLeft(at: start.addingTimeInterval(30)) == 95 && paused.elapsed(at: start.addingTimeInterval(30)) == 600,
                     "Paused: clocks hold")
        let mile = status("Walk", style: .walk, number: 0, left: nil, elapsed: 120)
        precondition(mile.secondsLeft(at: start.addingTimeInterval(3)) == nil && mile.elapsed(at: start.addingTimeInterval(3)) == 123,
                     "One-mile checks: no countdown")
        precondition(status(style: .done, left: nil, elapsed: 1500).elapsed(at: start.addingTimeInterval(60)) == 1500, "Done holds")
        precondition(running.showsSame(as: status(left: 80, elapsed: 615, at: 15)), "Clocks alone don't count as a change")
        precondition(!running.showsSame(as: status(paused: true)), "Pausing is a change")
        precondition(!running.showsSame(as: status(target: nil)), "Hiding the target is a change")
    }

    /// A tap at every phase switch, a stronger one when a hard effort starts or ends, none with
    /// haptics off, none for the first status, and none for a switch missed while disconnected.
    private static func wristTaps() {
        let walk = status("Walk", style: .walk, number: 1, target: nil)
        let jog = status("Jog", style: .jog, number: 2, target: nil, at: 1)
        let hard = status(number: 3, at: 2)
        let easy = status("Easy jog", style: .jog, number: 4, target: nil, at: 3)
        precondition(WatchLink.tap(from: nil, to: walk) == .none, "First status: no tap")
        precondition(WatchLink.tap(from: walk, to: status("Walk", style: .walk, number: 1, target: nil, at: 1)) == .none, "Same phase: no tap")
        precondition(WatchLink.tap(from: walk, to: jog) == .phase, "Phase switch")
        precondition(WatchLink.tap(from: jog, to: hard) == .hardEffort, "Hard effort starts")
        precondition(WatchLink.tap(from: hard, to: easy) == .hardEffort, "Hard effort ends")
        precondition(WatchLink.tap(from: hard, to: status(style: .done, number: -1, left: nil, at: 3)) == .hardEffort, "Last effort ends")
        precondition(WatchLink.tap(from: walk, to: status("Jog", style: .jog, number: 2, target: nil, haptics: false, at: 1)) == .none,
                     "Haptics off: no taps")
        precondition(WatchLink.tap(from: walk, to: status("Jog", style: .jog, number: 2, target: nil, at: 40)) == .none,
                     "No tap for a switch missed while disconnected")
    }

    /// Apple Watch, then AirPods Pro 3, Powerbeats Pro 2 or a strap (iOS 26+), then the
    /// after-the-run Apple Health lookup.
    private static func sourceOrder() {
        precondition(LiveHeartRate.sourceOrder == [.watch, .sensor, .healthLookup], "Source order")
        precondition(LiveHeartRate.liveSource(watchConnected: true, sensorSession: true) == .watch, "Watch first")
        precondition(LiveHeartRate.liveSource(watchConnected: false, sensorSession: true) == .sensor, "Then a sensor")
        precondition(LiveHeartRate.liveSource(watchConnected: false, sensorSession: false) == .healthLookup, "Then the lookup")
        precondition(LiveHeartRate.liveSource(watchConnected: true, sensorSession: false) == .watch, "Watch without a sensor")
    }

    /// Fitness checks take the finish heart rate from the best live source with a reading
    /// within 15 seconds of the finish.
    private static func finishReadingFromBestSource() {
        let finish = start.addingTimeInterval(900)
        func at(_ offset: Double, _ bpm: Double = 130) -> HeartReading { HeartReading(date: finish.addingTimeInterval(offset), bpm: bpm) }
        let both = LiveHeartRate.finishReading(watch: [at(-9, 128)], sensor: [at(1, 131)], finish: finish)
        precondition(both == .init(reading: at(-9, 128), source: .watch), "The watch wins even when a sensor reading is closer")
        precondition(both?.sourceTitle == "Apple Watch", "Labeled with its source")
        let sensorOnly = LiveHeartRate.finishReading(watch: [at(-40)], sensor: [at(2, 133)], finish: finish)
        precondition(sensorOnly == .init(reading: at(2, 133), source: .sensor), "A sensor when the watch has none within 15 s")
        precondition(sensorOnly?.sourceTitle == "Live heart rate", "Sensor label as before")
        precondition(LiveHeartRate.finishReading(watch: [at(-30)], sensor: [at(20)], finish: finish) == nil,
                     "Neither: the Apple Health lookup and manual entry, as before")
    }

    /// The watch not starting within 10 seconds, or dropping, switches to the iPhone's own
    /// sources with a short note and one more try. Nothing ever pauses or ends the iPhone workout.
    private static func fallbackAndReconnect() {
        var policy = WatchLinkPolicy()
        precondition(policy.handle(.end) == [] && policy.state == .idle, "Nothing to end")
        precondition(policy.handle(.begin) == [.startWatchApp] && policy.state == .starting, "Start the watch app; the iPhone session waits")
        precondition(policy.status == nil, "No note while starting")
        precondition(policy.handle(.connected) == [.useWatch] && policy.status == nil, "Connected: the watch is the source")
        precondition(policy.handle(.timedOut) == [] && policy.state == .connected, "A late timer changes nothing")
        precondition(policy.handle(.dropped) == [.useIPhoneSources, .startWatchApp], "Dropped: iPhone sources, one more try")
        precondition(policy.status == WatchLinkPolicy.disconnected, "Short note")
        precondition(policy.handle(.timedOut) == [] && policy.state == .fallback, "Only one try")
        precondition(policy.handle(.dropped) == [] && policy.handle(.timedOut) == [], "No more tries")
        precondition(policy.handle(.connected) == [.useWatch] && policy.status == nil, "The watch comes back on its own")
        precondition(policy.handle(.end) == [.endWatch] && policy.state == .idle && policy.status == nil, "End from iPhone")

        var slow = WatchLinkPolicy()
        _ = slow.handle(.begin)
        precondition(slow.handle(.timedOut) == [.useIPhoneSources, .startWatchApp], "Not started in 10 s: iPhone sources, one more try")
        precondition(slow.status == WatchLinkPolicy.notStarted, "Short note")
        precondition(slow.handle(.connected) == [.useWatch], "The retry connects")
        precondition(WatchLinkPolicy.startTimeout == 10, "10 seconds")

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
                precondition(actions.allSatisfy { [.startWatchApp, .useWatch, .useIPhoneSources].contains($0) },
                             "Only source changes while the workout runs")
            }
            precondition(starts <= 1 + failures, "One try per failure")
            precondition(policy.handle(.end).allSatisfy { $0 == .endWatch }, "Ending only ends the watch")
        }
    }
}
#endif
