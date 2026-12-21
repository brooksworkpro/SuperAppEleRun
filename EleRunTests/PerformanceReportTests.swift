import Foundation
import Testing
@testable import EleRun

@Suite enum PerformanceReportTests {
    private static var cal: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = .gmt
        return cal
    }
    private static let now = Date(timeIntervalSince1970: 1_760_000_000)
    private static func report(_ rows: [WorkoutRecord]) -> PerformanceReport {
        PerformanceReport(rows, weekOf: now, now: now, calendar: cal)
    }
    private static func run(_ day: Int, _ meters: Double = 1000, bpm: Double = 130) -> WorkoutRecord {
        var w = ElevationExperienceChecks.run(days: day, meters: meters)
        w.capture?.startedAt = w.date
        w.capture?.finishedAt = w.date.addingTimeInterval(600)
        w.capture?.heartRate = (0..<10).map { HeartReading(date: w.date.addingTimeInterval(60 * Double($0)), bpm: bpm) }
        return w
    }

    @Test static func comparesSameTimeAndEachIDOnlyOnce() throws {
        let today = run(0, 1200)
        var tooLate = run(7)
        tooLate.date.addTimeInterval(60)
        let r = report([today, today, run(-1), run(7), tooLate])
        #expect(r.current.seconds == 600 && r.current.days == 1 && r.current.records.count == 1)
        #expect(r.current.longestJog == 120 && r.current.completed == 1)
        #expect(r.previous.records.count == 1)
        #expect(r.pace?.before == 0.6 && r.pace?.after == 0.5)
        #expect(r.bests.first { $0.kind == .distance }?.workout.id == today.id)
    }

    @Test static func noPaceClaimFromEditsGapsOrOtherPlans() {
        var a = run(0)
        a.distanceWasEdited = true
        var b = run(0)
        b.capture?.gaps = 1
        var c = run(0)
        c.training?.plan?.phases[1].kind = .walk
        #expect(report([a,b,c,run(7)]).pace == nil)
        #expect(!report([a,b]).bests.contains { $0.kind == .distance })
        #expect(report([]).bests.isEmpty)
    }

    @Test static func pulseNeedsMatchedPlansPaceAndCoverage() {
        let history = [run(0,bpm: 133),run(1,bpm: 131),run(29,bpm: 146),run(31,bpm: 144)]
        let r = report(history)
        #expect(r.pulse?.count == 4 && r.pulse?.before == 145 && r.pulse?.after == 132)
        var sparse = history
        sparse[0].capture?.heartRate = []
        #expect(report(sparse).pulse == nil)
        var fast = history
        fast[0] = run(0, 1800)
        #expect(report(fast).pulse == nil)
        var other = history
        other[0].capture?.heartRateSource = "Other"
        #expect(report(other).pulse == nil)
    }

    @Test static func recoveryUsesSameSourceAndNeverInvertsAnIncrease() {
        func sample(_ offset: Double, _ bpm: Double, _ source: String = "Watch") -> RecoveryPair.Sample {
            .init(time: now.addingTimeInterval(offset), bpm: bpm, source: source)
        }
        let pair = RecoveryPair(end: now, readings: [sample(-2,142),sample(58,148),sample(60,113,"Phone")])
        #expect(pair?.initial == 142 && pair?.later == 148 && pair?.seconds == 60)
        #expect(RecoveryPair(end: now, readings: [sample(0,140),sample(60,120,"Phone")]) == nil)
        #expect(RecoveryPair(end: now, readings: [sample(0,140),sample(80,105)]) == nil)
        #expect(RecoveryPair(end: now, readings: [sample(0,.nan),sample(60,120)]) == nil)
    }

    @Test static func seasonalPaletteFollowsCalendarWithoutLocation() throws {
        let expected: [ClimbSeason] = [.winter,.winter,.spring,.spring,.spring,.summer,.summer,.summer,.autumn,.autumn,.autumn,.winter]
        for month in 1...12 {
            let date = try #require(cal.date(from: .init(year: 2026, month: month, day: 1)))
            #expect(ClimbSeason.at(date, timeZone: .gmt) == expected[month - 1])
        }
    }

    @Test static func savedMomentPriority() {
        let workout = run(0)
        let highlight = ClimbHighlight(title: "Test", detail: "Test", symbol: "flag", moment: .fiveK)
        #expect(CoachMoment.finish(workout, highlight: highlight, summit: true, reward: true, history: []) == .summit)
        #expect(CoachMoment.finish(workout, highlight: highlight, summit: false, reward: true, history: []) == .fiveK)
        #expect(CoachMoment.finish(workout, highlight: nil, summit: false, reward: true, history: []) == .unlock)
        #expect(CoachMoment.finish(workout, highlight: nil, summit: false, reward: false, history: []) == .completion)
    }
}
