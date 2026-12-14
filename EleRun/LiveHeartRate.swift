import Foundation

/// Live heart rate rules (the Apple Watch, or iOS 26+ workout session readings from a sensor). Pure and in-memory: no HealthKit.
/// Readings are only ever the ones a sensor sent; gaps are never filled.
enum LiveHeartRate {
    /// A reading older than this shows dimmed on the workout screen.
    static let staleAfter: TimeInterval = 30
    /// The finish heart rate of a one-mile check uses a live reading this close to the finish.
    static let finishWindow: TimeInterval = 15
    /// In an effort's time in range, a reading counts until the next one, for at most this long.
    static let readingSpan: TimeInterval = 10

    /// Estimated maximum heart rate, 211 − 0.64 × age (Nes 2013, HUNT Fitness Study; typical
    /// error about 11 bpm). An estimate, not a measured maximum.
    static func estimatedMaximum(age: Int) -> Double { 211 - 0.64 * Double(age) }

    /// The hard-effort target: 85–95% of the estimated maximum, rounded to whole bpm.
    static func target(age: Int) -> ClosedRange<Int> {
        let maximum = estimatedMaximum(age: age)
        return Int((0.85 * maximum).rounded())...Int((0.95 * maximum).rounded())
    }

    typealias Zone = HeartRateZone

    /// Compares the shown (whole) bpm with the target.
    static func zone(_ bpm: Double, target: ClosedRange<Int>) -> Zone {
        HeartRateZone(bpm, lower: target.lowerBound, upper: target.upperBound)
    }

    /// Where live heart rate comes from, best first. The after-the-run Apple Health lookup
    /// fills in when no live source covered the workout.
    enum Source: Equatable, Sendable { case watch, sensor, healthLookup }
    static let sourceOrder: [Source] = [.watch, .sensor, .healthLookup]

    /// The live source a workout or check uses: the Apple Watch while its session is connected,
    /// then the iPhone workout session's sensor (iOS 26+), then the lookup after the run.
    static func liveSource(watchConnected: Bool, sensorSession: Bool) -> Source {
        sourceOrder.first {
            switch $0 {
            case .watch: watchConnected
            case .sensor: sensorSession
            case .healthLookup: true
            }
        } ?? .healthLookup
    }

    struct FinishReading: Equatable {
        var reading: HeartReading
        var source: Source
        /// How the finish heart rate is labeled and recorded.
        var sourceTitle: String { source == .watch ? "Apple Watch" : "Live heart rate" }
    }

    /// The finish heart rate from the best live source that has a reading within 15 seconds
    /// of the finish: the Apple Watch, then a sensor.
    static func finishReading(watch: [HeartReading], sensor: [HeartReading], finish: Date) -> FinishReading? {
        for source in sourceOrder {
            let readings: [HeartReading] = switch source {
            case .watch: watch
            case .sensor: sensor
            case .healthLookup: []
            }
            if let reading = finishReading(readings, finish: finish) { return FinishReading(reading: reading, source: source) }
        }
        return nil
    }

    static func isStale(_ reading: HeartReading, at now: Date) -> Bool {
        now.timeIntervalSince(reading.date) > staleAfter
    }

    /// The live reading closest to the finish, within 15 seconds either side and in the
    /// finish-pulse range the checks accept. The earlier one wins a tie.
    static func finishReading(_ readings: [HeartReading], finish: Date) -> HeartReading? {
        readings.filter {
            $0.bpm.isFinite && (40...220).contains($0.bpm) && abs($0.date.timeIntervalSince(finish)) <= finishWindow
        }.min {
            let left = abs($0.date.timeIntervalSince(finish)), right = abs($1.date.timeIntervalSince(finish))
            return left != right ? left < right : $0.date < $1.date
        }
    }

    /// Whether `reading` is already in `readings`: the same sample can arrive live and from
    /// Apple Health, and is kept once.
    static func contains(_ readings: [HeartReading], _ reading: HeartReading) -> Bool {
        readings.suffix(16).contains { abs($0.date.timeIntervalSince(reading.date)) < 0.05 }
    }

    /// Live readings that cover the workout make the after-the-run Apple Health lookup
    /// unnecessary; otherwise it runs as before.
    static func needsHealthLookup(_ capture: WorkoutCapture) -> Bool {
        !(capture.liveHeartRate == true && WorkoutHeartRate(capture: capture).hasFullCoverage)
    }

    struct EffortTime: Equatable, Identifiable {
        let number: Int
        /// Active seconds of the effort that were recorded.
        let seconds: Double
        /// Seconds with a reading (each counts until the next, for at most 10 seconds).
        let covered: Double
        let inRange: Double
        var id: Int { number }
    }

    /// Time in the target range for each hard effort reached, from the recorded readings.
    /// Readings in pauses don't count; neither does time more than 10 seconds after a reading.
    static func efforts(_ capture: WorkoutCapture, phases: [WorkoutPhase], target: ClosedRange<Int>) -> [EffortTime] {
        guard let window = WorkoutHeartRateWindow(capture) else { return [] }
        let intervals = window.activeIntervals
        let wallActive = intervals.reduce(0) { $0 + $1.duration }
        let recorded = capture.recordedSeconds.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
        let duration = min(recorded ?? wallActive, wallActive)
        func offset(_ date: Date) -> Double {
            intervals.reduce(0.0) { $0 + max(0, min(date, $1.end).timeIntervalSince($1.start)) }
        }
        let readings = capture.heartRate.filter(window.includes)
            .map { (offset: offset($0.date), bpm: $0.bpm) }
            .sorted { $0.offset < $1.offset }
        var result: [EffortTime] = []
        var start = 0.0
        var number = 0
        for phase in phases {
            defer { start += phase.seconds }
            guard phase.isHard else { continue }
            number += 1
            guard start < duration else { break }
            let end = min(start + phase.seconds, duration)
            var covered = 0.0, inRange = 0.0
            for (index, reading) in readings.enumerated() where reading.offset >= start && reading.offset < end {
                let next = readings.indices.contains(index + 1) ? readings[index + 1].offset : .infinity
                let span = max(0, min(next, reading.offset + readingSpan, end) - reading.offset)
                covered += span
                if zone(reading.bpm, target: target) == .within { inRange += span }
            }
            result.append(EffortTime(number: number, seconds: end - start, covered: covered, inRange: inRange))
        }
        return result
    }

    /// The steps EleRun takes with a live workout builder when a session ends (shared with the
    /// watch app). There is no step that saves: the builder's workout is always discarded.
    typealias ClosingStep = WorkoutBuilderClosing.Step

    static func closingSteps(collecting: Bool) -> [ClosingStep] { WorkoutBuilderClosing.steps(collecting: collecting) }

    static func close(_ builder: some DiscardOnlyWorkoutBuilder, collecting: Bool, at date: Date) async {
        await WorkoutBuilderClosing.close(builder, collecting: collecting, at: date)
    }
}
