import Foundation
import Testing
@testable import EleRun

@Suite enum ExpeditionTests {
    private static let now = Date(timeIntervalSince1970: 1_780_000_000)
    private static func climb(_ gain: Double, daysAgo: Int = 0, distance: Double = 10_000) -> WorkoutRecord {
        let date = now.addingTimeInterval(-Double(daysAgo) * 86_400)
        let totals = RecordedElevation(ascentMeters: gain, observedDistanceMeters: distance)
        let capture = WorkoutCapture(mode: .outdoor, recordedSeconds: 3600, distanceMeters: distance,
                                     elevationTotals: totals)
        return WorkoutRecord(date: date, title: "Hills", seconds: 3600, distanceKM: distance / 1000,
                             effort: .moderate, capture: capture)
    }

    private static func progress(_ runs: [WorkoutRecord], demo: Bool = false) -> ExpeditionProgress {
        ExpeditionProgress(workouts: runs, now: now, isDemo: demo)
    }

    private static func treadmill(_ seconds: Double, daysAgo: Int = 0) -> WorkoutRecord {
        WorkoutRecord(date: now.addingTimeInterval(-Double(daysAgo) * 86_400), title: "Indoor walk",
                      seconds: seconds, effort: .light, capture: WorkoutCapture(mode: .indoor, recordedSeconds: seconds))
    }
    private static func timed(_ runs: [WorkoutRecord], demo: Bool = false) -> ExpeditionProgress {
        ExpeditionProgress(workouts: runs, now: now, isDemo: demo, measure: .time)
    }

    @Test static func aThirtySecondStartCountsOnTheTreadmill() {
        let first = treadmill(30, daysAgo: 2)
        #expect(timed([first]).remaining(.primrose, units: .imperial) == "29 min 30 sec")
        let next = treadmill(1769.5, daysAgo: 1)
        let almost = timed([first, next])
        #expect(almost.remaining(.primrose, units: .metric) == "1 sec")
        #expect(almost.displayedGain(for: .primrose, units: .metric) == "29 min 59 sec")
        #expect(almost.reached.isEmpty)
        let finish = treadmill(1)
        let history = [next, finish, first, finish]
        let result = timed(history)
        #expect(result.total == 1800.5)
        #expect(result.reached[.primrose]?.id == finish.id)
        #expect(result.earned(by: finish.id) == [.primrose])
        #expect(result.fraction(.primrose) == 1)
        #expect(result.climbs == 3)
        #expect(result.next == .arthur)
        #expect(progress(history).total == 0)
        #expect(timed(history, demo: true).total == 0)
    }

    @Test static func bothRoutesStayIndependentAcrossMixedWorkouts() {
        let hills = climb(100)
        let flat = climb(0, daysAgo: 1)
        let indoor = treadmill(900, daysAgo: 2)
        let history = [hills, flat, indoor]
        let result = timed(history)
        #expect(result.total == 8100)
        #expect(result.reached[.primrose]?.id == flat.id)
        #expect(result.reached[.arthur]?.id == hills.id)
        #expect(result.wristExpedition(capture: hills.capture, units: .metric) == nil)
        #expect(progress(history).total == 100)
        #expect(progress(history).reached[.primrose]?.id == hills.id)
        #expect(ExpeditionMeasure.time.achievement(.primrose, units: .imperial) == "30 min of active time")
        #expect(ExpeditionMeasure.elevation.achievement(.primrose, units: .metric) == "63 m of elevation gain")
    }

    @Test static func onlyRecordedActiveTimeEarnsCamps() {
        var run = treadmill(450)
        run.seconds = 3600
        #expect(timed([run]).total == 450)
        #expect(timed([run]).stops.first?.crossing?.id == run.id)
        run.seconds = 449
        #expect(timed([run]).stops.first?.crossing == nil)
        for seconds in [Double.nan, .infinity, -1, 0, 86_401] {
            run.capture?.recordedSeconds = seconds
            #expect(timed([run]).total == 0)
        }
        run.capture?.recordedSeconds = nil
        #expect(timed([run]).total == 0)
        run.capture = nil
        #expect(timed([run, treadmill(600, daysAgo: -1)]).total == 0)
    }

    @Test static func followingAMountainKeepsIntermediateAwards() {
        let short = timed([treadmill(5400)])
        #expect(short.goal(ExpeditionPeak.fuji.id) == .fuji)
        #expect(short.goal(ExpeditionPeak.arthur.id) == .scafell)
        #expect(short.goal(-100) == .scafell)
        #expect(short.reached.count == 2)
        let complete = timed((1...48).map { treadmill(1800, daysAgo: $0) })
        #expect(complete.stops.count == 32)
        #expect(complete.stops.allSatisfy { $0.crossing != nil })
        #expect(complete.reached[.everest]?.workouts == 48)
        #expect(complete.measure.label(.everest, units: .metric) == "24 hr")
        #expect(complete.next == nil)
        #expect(complete.goal(nil) == .everest)
    }

    @Test static func heightsAndOrderAreStable() {
        #expect(ExpeditionPeak.allCases.map(\.rawValue) == [63, 251, 978, 1085, 1345, 3776, 5895, 8849])
        #expect(ExpeditionPeak.allCases.map(\.position) == Array(1...8))
        #expect(ExpeditionPeak.primrose.elevation(.metric) == "63 m")
        #expect(ExpeditionPeak.primrose.elevation(.imperial) == "207 ft")
        #expect(progress([]).next == .primrose)
        #expect(progress([]).fraction(.primrose) == 0)
    }

    @Test static func exactBoundaryAndCarryForward() {
        let earlier = climb(62.75, daysAgo: 4)
        let over = climb(0.25, daysAgo: 2)
        let partial = progress([earlier])
        #expect(partial.reached.isEmpty)
        #expect(partial.remaining(.primrose, units: .metric) == "<1 m")
        let combined = progress([over, earlier])
        #expect(combined.total == 63)
        #expect(combined.earned(by: over.id) == [.primrose])
        #expect(combined.reached[.primrose]?.date == over.date)
        #expect(combined.fraction(.primrose) == 1)
        #expect(combined.next == .arthur)
        #expect(combined.remaining(.arthur, units: .metric) == "188 m")
    }

    @Test static func roundingCannotSuggestAnEarlySummit() {
        let near = progress([climb(62.99)])
        #expect(near.displayedGain(for: .primrose, units: .metric) == "<63 m")
        #expect(near.displayedGain(for: .primrose, units: .imperial) == "<207 ft")
        #expect(near.next == .primrose)
        let reached = progress([climb(63)])
        #expect(reached.displayedGain(for: .primrose, units: .metric) == "63 m")
        #expect(reached.displayedGain(for: .primrose, units: .imperial) == "207 ft")
    }

    @Test static func fractionsAccumulateAcrossSmallClimbs() {
        let result = progress((0..<630).map { climb(0.1, daysAgo: $0) })
        #expect(result.climbs == 630)
        #expect(result.reached[.primrose]?.workouts == 630)
        #expect(result.total == 63)
    }

    @Test static func oneWorkoutCanReachMultipleSummitsButEachWorkoutCountsOnce() {
        let a = climb(970, daysAgo: 4)
        let b = climb(400, daysAgo: 1)
        let result = progress([b, b, a, a])
        #expect(result.total == 1370)
        #expect(result.climbs == 2)
        #expect(result.earned(by: a.id) == [.primrose, .arthur])
        #expect(result.earned(by: b.id) == [.scafell, .wyddfa, .nevis])
        #expect(result.reached[.nevis]?.workouts == 2)
        #expect(result.next == .fuji)
    }

    @Test static func changingOrRemovingAWorkoutRebuildsTheTrail() {
        var original = climb(60, daysAgo: 2)
        let recent = climb(5)
        #expect(progress([original, recent]).reached[.primrose]?.id == recent.id)
        original.distanceKM = 8
        #expect(progress([original, recent]).next == .primrose)
        #expect(progress([recent]).total == 5)
        original.distanceKM = nil
        original.distanceWasEdited = true
        #expect(progress([original]).total == 0)
    }

    @Test static func noCreditForManualIndoorMissingOrDamagedReadings() {
        var manual = climb(300)
        manual.capture = nil
        var indoor = climb(300)
        indoor.capture?.mode = .indoor
        var gap = climb(300)
        gap.capture?.gaps = 1
        var short = climb(300)
        short.capture?.elevationTotals?.observedDistanceMeters = 7999
        var badClock = climb(300)
        badClock.seconds = .nan
        let entries = [manual, indoor, gap, short, badClock, climb(300, daysAgo: -1),
                       climb(.infinity), climb(.nan), climb(0), climb(-100), climb(12_000)]
        let result = progress(entries)
        #expect(result.total == 0 && result.climbs == 0)
        #expect(result.reached.isEmpty)
        #expect(progress([climb(400)], demo: true).reached.isEmpty)
    }

    @Test static func weeklyAndLifetimeClimbsUseTheSameCoverageCutoff() {
        #expect(WeekComparison.Metric.ascent.amount(in: climb(12_000)) == nil)
        var run = climb(88)
        run.capture?.elevationTotals?.observedDistanceMeters = 8000
        run.distanceKM = 9
        #expect(WeekComparison.Metric.ascent.amount(in: run) == 88)
        #expect(progress([run]).total == 88)
        run.distanceKM = 8.999
        #expect(WeekComparison.Metric.ascent.amount(in: run) == nil)
        #expect(progress([run]).climbs == 0)
    }

    @Test static func eachLegHasDistinctCampsAndTheOriginalSummit() throws {
        let route = ExpeditionStop.route
        #expect(route.count == ExpeditionPeak.allCases.count * 4)
        #expect(Set(route.map(\.id)).count == route.count)
        #expect(zip(route, route.dropFirst()).allSatisfy { $0.target < $1.target })
        for peak in ExpeditionPeak.allCases {
            let stops = route.filter { $0.peak == peak }
            #expect(stops.map(\.stage) == ExpeditionStop.Stage.allCases)
            #expect(stops.last?.target == peak.meters)
        }
        let first = try #require(route.first)
        let workout = climb(first.target)
        let result = progress([workout])
        #expect(result.stops.first?.crossing?.id == workout.id)
        #expect(result.reached.isEmpty)
        #expect(result.equippedLamp(ExpeditionPeak.primrose.id) == nil)
    }

    @Test static func lightsAndCampHistoryFollowRealCrossings() {
        let a = climb(63, daysAgo: 1)
        let b = climb(200)
        let result = progress([b,a])
        #expect(result.at(.primrose).allSatisfy { $0.crossing?.id == a.id })
        #expect(result.at(.arthur).allSatisfy { $0.crossing?.id == b.id })
        #expect(result.equippedLamp(ExpeditionPeak.arthur.id) == .arthur)
        #expect(result.equippedLamp(42) == nil)
        #expect(progress([a]).equippedLamp(ExpeditionPeak.arthur.id) == nil)
        #expect(progress([a,b], demo: true).stops.allSatisfy { $0.crossing == nil })
    }

    @Test static func completionPreservesActualLifetimeGain() {
        let result = progress((0..<9).map { climb(1000, daysAgo: $0) })
        #expect(result.total == 9000)
        #expect(result.next == nil)
        #expect(result.focus == .everest)
        #expect(result.reached.count == 8)
        #expect(result.fraction(.everest) == 1)
        #expect(result.remaining(.everest, units: .metric) == "0 m")
    }
}
