import Foundation

/// Live heart rate rules (iOS 26+ workout session readings). Pure and in-memory: no HealthKit.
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

    enum Zone: Equatable { case below, within, above }

    /// Compares the shown (whole) bpm with the target.
    static func zone(_ bpm: Double, target: ClosedRange<Int>) -> Zone {
        let shown = Int(bpm.rounded())
        if shown < target.lowerBound { return .below }
        if shown > target.upperBound { return .above }
        return .within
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

    /// The only steps EleRun takes with a live workout builder when a session ends. There is
    /// no step that saves: the builder's workout is always discarded.
    enum ClosingStep: Equatable { case endCollection, discard }

    static func closingSteps(collecting: Bool) -> [ClosingStep] {
        collecting ? [.endCollection, .discard] : [.discard]
    }

    static func close(_ builder: some DiscardOnlyWorkoutBuilder, collecting: Bool, at date: Date) async {
        for step in closingSteps(collecting: collecting) {
            switch step {
            case .endCollection:
                do { try await builder.endCollection(at: date) }
                catch { NSLog("EleRun live heart rate collection did not end cleanly.") }
            case .discard:
                builder.discardWorkout()
            }
        }
    }
}

/// What EleRun may do with a live workout builder at the end. It has no finish call, so the
/// builder's workout can't be saved; saving to Apple Health stays the person's export choice.
protocol DiscardOnlyWorkoutBuilder: Sendable {
    func endCollection(at endDate: Date) async throws
    func discardWorkout()
}
