#if DEBUG
import Foundation

/// Explicit, in-memory checks for live heart rate (iOS 26+ workout session readings). DEBUG
/// only; never run at startup.
@MainActor
enum LiveHeartRateChecks {
    static func run() {
        targetMath()
        staleReadings()
        finishReadingSelection()
        coverageWithSimulatedReadings()
        effortTimeInRange()
        sameSampleKeptOnce()
        builderWorkoutIsNeverSaved()
        savedDataStaysCompatible()
        print("LiveHeartRateChecks passed")
    }

    private static let start = Date(timeIntervalSinceReferenceDate: 820_000_000)

    /// 211 − 0.64 × age (Nes 2013); 85–95% rounded to whole bpm; the shown bpm decides the zone.
    private static func targetMath() {
        precondition(abs(LiveHeartRate.estimatedMaximum(age: 45) - 182.2) < 0.0001, "Nes 2013 maximum")
        precondition(LiveHeartRate.target(age: 45) == 155...173, "45: \(LiveHeartRate.target(age: 45))")
        precondition(LiveHeartRate.target(age: 30) == 163...182, "30: \(LiveHeartRate.target(age: 30))")
        precondition(LiveHeartRate.target(age: 70) == 141...158, "70: \(LiveHeartRate.target(age: 70))")
        let target = LiveHeartRate.target(age: 45)
        let zones: [(Double, LiveHeartRate.Zone)] = [(154, .below), (154.4, .below), (154.5, .within), (155, .within),
                                                     (173, .within), (173.4, .within), (173.6, .above), (190, .above)]
        for (bpm, zone) in zones { precondition(LiveHeartRate.zone(bpm, target: target) == zone, "Zone of \(bpm)") }
    }

    /// Over 30 seconds: the real reading, dimmed. Over 60: no reading shown (as before). Without
    /// live heart rate (iOS 17–25) nothing is ever dimmed. No reading is ever made up.
    private static func staleReadings() {
        let session = ActiveSession(startedAt: start, kind: .walkRun, resumedAt: start, goalMinutes: 20)
        var capture = WorkoutCapture(mode: .indoor, startedAt: start)
        let reading = HeartReading(date: start.addingTimeInterval(100), bpm: 148)
        capture.heartRate = [reading]
        func stat(age: Double, live: Bool) -> WorkoutLiveStat {
            let now = reading.date.addingTimeInterval(age)
            return WorkoutLiveStats(session: session, date: now, capture: capture, distanceMeters: 0, currentSpeed: nil,
                                    speedDate: nil, currentHR: reading, units: .metric, dimsStaleHeartRate: live, now: now).third
        }
        precondition(!LiveHeartRate.isStale(reading, at: reading.date.addingTimeInterval(30)), "30 s is fresh")
        precondition(LiveHeartRate.isStale(reading, at: reading.date.addingTimeInterval(30.5)), "30.5 s is stale")
        let fresh = stat(age: 10, live: true), old = stat(age: 31, live: true), gone = stat(age: 61, live: true)
        precondition(fresh.value == "148" && !fresh.dimmed, "Fresh reading shows normally")
        precondition(old.value == "148" && old.dimmed, "Over 30 s: the same reading, dimmed")
        precondition(gone.value == "—" && !gone.dimmed, "Over 60 s: no reading")
        precondition(stat(age: 45, live: false).value == "148" && !stat(age: 45, live: false).dimmed,
                     "Without live heart rate the display is unchanged")
    }

    /// Closest to the finish within 15 seconds either side, in 40–220 bpm; earlier wins a tie.
    private static func finishReadingSelection() {
        let finish = start.addingTimeInterval(900)
        func at(_ offset: Double, _ bpm: Double = 130) -> HeartReading { HeartReading(date: finish.addingTimeInterval(offset), bpm: bpm) }
        precondition(LiveHeartRate.finishReading([at(-20), at(-8), at(5)], finish: finish) == at(5), "Closest wins")
        precondition(LiveHeartRate.finishReading([at(-4, 128), at(4, 132)], finish: finish) == at(-4, 128), "Tie: earlier")
        precondition(LiveHeartRate.finishReading([at(-16), at(15.5)], finish: finish) == nil, "Nothing within 15 s")
        precondition(LiveHeartRate.finishReading([at(-15), at(16)], finish: finish) == at(-15), "15 s counts")
        precondition(LiveHeartRate.finishReading([at(1, 35), at(2, 230), at(9, 141)], finish: finish) == at(9, 141),
                     "Outside the finish-pulse range is skipped")
    }

    private static func capture(seconds: Double, every step: Double, skipping gap: ClosedRange<Double>? = nil,
                                pauses: [WorkoutPause] = []) -> WorkoutCapture {
        var capture = WorkoutCapture(mode: .outdoor, startedAt: start)
        capture.finishedAt = start.addingTimeInterval(seconds + pauses.reduce(0) { $0 + (($1.end ?? $1.start).timeIntervalSince($1.start)) })
        capture.recordedSeconds = seconds
        capture.pauses = pauses
        capture.liveHeartRate = true
        var offset = 2.0
        while offset < (capture.finishedAt ?? start).timeIntervalSince(start) {
            if gap?.contains(offset) != true { capture.heartRate.append(HeartReading(date: start.addingTimeInterval(offset), bpm: 120)) }
            offset += step
        }
        return capture
    }

    /// The existing 90% whole-minute rule decides coverage; covered live workouts skip the
    /// after-the-run Health lookup, anything else still runs it.
    private static func coverageWithSimulatedReadings() {
        let every5 = capture(seconds: 1_200, every: 5)
        precondition(WorkoutHeartRate(capture: every5).hasFullCoverage, "A reading every 5 s covers 20 minutes")
        precondition(!LiveHeartRate.needsHealthLookup(every5), "Covered live readings: no Health lookup")
        let gap = capture(seconds: 1_200, every: 5, skipping: 300...600)
        precondition(!WorkoutHeartRate(capture: gap).hasFullCoverage, "A 5-minute gap in 20 isn't covered")
        precondition(LiveHeartRate.needsHealthLookup(gap), "Partly covered: the Health lookup still runs")
        let sparse = capture(seconds: 1_200, every: 75)
        precondition(!WorkoutHeartRate(capture: sparse).hasFullCoverage, "A reading every 75 s isn't coverage")
        var notLive = every5
        notLive.liveHeartRate = nil
        precondition(LiveHeartRate.needsHealthLookup(notLive), "Without live readings the lookup runs as before")
        let summary = WorkoutHeartRate(capture: every5)
        precondition(summary.count == every5.heartRate.count && summary.average == 120 && summary.maximum == 120,
                     "Average and maximum use only the recorded readings")
    }

    /// Each effort counts time from a reading to the next, at most 10 s, inside the effort.
    private static func effortTimeInRange() {
        guard let phases = CardioPlanner.intervalPhases(kind: .walkRun, main: 1_200, jogCap: nil) else {
            preconditionFailure("Interval layout")
        }
        let target = LiveHeartRate.target(age: 45)
        var bounds: [(Double, Double)] = []
        var cursor = 0.0
        for phase in phases {
            if phase.isHard { bounds.append((cursor, cursor + phase.seconds)) }
            cursor += phase.seconds
        }
        precondition(bounds.count >= 2, "At least two efforts")
        var recorded = WorkoutCapture(mode: .outdoor, startedAt: start)
        recorded.recordedSeconds = cursor
        recorded.finishedAt = start.addingTimeInterval(cursor)
        for second in stride(from: 0.0, to: cursor, by: 5) {
            let first = second >= bounds[0].0 && second < bounds[0].1
            let second2 = second >= bounds[1].0 && second < bounds[1].1
            // Effort 1 in range with a 30-second gap; effort 2 below the range.
            if first, second >= bounds[0].0 + 60, second < bounds[0].0 + 90 { continue }
            recorded.heartRate.append(HeartReading(date: start.addingTimeInterval(second),
                                                   bpm: first ? 164 : second2 ? 140 : 110))
        }
        let efforts = LiveHeartRate.efforts(recorded, phases: phases, target: target)
        let length = bounds[0].1 - bounds[0].0
        precondition(efforts.count == bounds.count, "One row per effort reached")
        // Six readings (30 s) are missing; the one before the gap counts 10 s instead of 5.
        precondition(abs(efforts[0].covered - (length - 25)) < 0.001 && abs(efforts[0].inRange - (length - 25)) < 0.001,
                     "Effort 1: \(efforts[0])")
        precondition(abs(efforts[1].covered - length) < 0.001 && efforts[1].inRange == 0, "Effort 2: \(efforts[1])")
        var early = recorded
        early.recordedSeconds = bounds[1].0 + 30
        early.finishedAt = start.addingTimeInterval(bounds[1].0 + 30)
        let stopped = LiveHeartRate.efforts(early, phases: phases, target: target)
        precondition(stopped.count == 2 && abs(stopped[1].seconds - 30) < 0.001, "An effort cut short counts its recorded part")
        var paused = recorded
        paused.pauses = [WorkoutPause(start: start.addingTimeInterval(bounds[1].0 - 10), end: start.addingTimeInterval(bounds[1].0 + 50))]
        paused.finishedAt = start.addingTimeInterval(cursor + 60)
        let afterPause = LiveHeartRate.efforts(paused, phases: phases, target: target)
        precondition(afterPause[1].covered <= length, "Readings in a pause don't count")
    }

    /// A sample that arrives live and again from Apple Health is kept once.
    private static func sameSampleKeptOnce() {
        let readings = [HeartReading(date: start, bpm: 130), HeartReading(date: start.addingTimeInterval(5), bpm: 131)]
        precondition(LiveHeartRate.contains(readings, HeartReading(date: start.addingTimeInterval(5.02), bpm: 131)), "Same sample")
        precondition(!LiveHeartRate.contains(readings, HeartReading(date: start.addingTimeInterval(5.5), bpm: 131)), "New sample")
    }

    /// The end of a session can only end collection and discard; there is no save step.
    private static func builderWorkoutIsNeverSaved() {
        precondition(LiveHeartRate.closingSteps(collecting: true) == [.endCollection, .discard], "Collecting: end, discard")
        precondition(LiveHeartRate.closingSteps(collecting: false) == [.discard], "Prepared only: discard")
        for collecting in [true, false] {
            let builder = RecordingBuilder()
            let done = DispatchSemaphore(value: 0)
            Task.detached {
                await LiveHeartRate.close(builder, collecting: collecting, at: Date(timeIntervalSinceReferenceDate: 0))
                done.signal()
            }
            done.wait()
            precondition(builder.calls == (collecting ? ["endCollection", "discardWorkout"] : ["discardWorkout"]),
                         "Builder calls: \(builder.calls)")
        }
    }

    private final class RecordingBuilder: DiscardOnlyWorkoutBuilder, @unchecked Sendable {
        private let lock = NSLock()
        private var log: [String] = []
        var calls: [String] { lock.withLock { log } }
        func endCollection(at endDate: Date) async throws { lock.withLock { log.append("endCollection") } }
        func discardWorkout() { lock.withLock { log.append("discardWorkout") } }
    }

    /// The new optional fields round-trip and are absent from older data.
    private static func savedDataStaysCompatible() {
        let decoder = JSONDecoder(), encoder = JSONEncoder()
        guard let preferences = try? decoder.decode(RunnerPreferences.self, from: encoder.encode(RunnerPreferences())) else {
            preconditionFailure("Preferences decode")
        }
        precondition(preferences.medicationAffectsHeartRate == nil, "Medication setting defaults to off")
        var capture = WorkoutCapture(mode: .indoor, startedAt: start)
        guard let old = try? decoder.decode(WorkoutCapture.self, from: encoder.encode(capture)) else {
            preconditionFailure("Capture decode")
        }
        precondition(old.liveHeartRate == nil, "Older captures have no live flag")
        capture.liveHeartRate = true
        precondition((try? decoder.decode(WorkoutCapture.self, from: encoder.encode(capture)))?.liveHeartRate == true,
                     "Live flag round-trips")
    }
}
#endif
