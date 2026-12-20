import Foundation
import SwiftUI
import Testing
@testable import EleRun

@Suite enum PaceTraceTests {
    static let start = Date(timeIntervalSince1970: 1_760_000_000)
    static func at(_ seconds: Double) -> Date { start.addingTimeInterval(seconds) }

    static let plan = TrainingPlan(stage: 1, title: "Walk & jog", reason: "", phases: [
        WorkoutPhase(id: 3, title: "Easy jog", seconds: 120, cue: "", kind: .jog),
        WorkoutPhase(id: 4, title: "Walk", seconds: 30, cue: "", kind: .walk),
        WorkoutPhase(id: 8, title: "Easy jog", seconds: 120, cue: "", kind: .jog),
        WorkoutPhase(id: 9, title: "Cool down", seconds: 30, cue: "", kind: .coolDown)
    ])

    struct Fixture {
        var session: ActiveSession
        var capture: WorkoutCapture
        var date: Date
        var now: Date
        var speed: Double? = nil
        var speedDate: Date? = nil
        var live: WorkoutLiveStats {
            WorkoutLiveStats(session: session, date: date, capture: capture, distanceMeters: capture.distanceMeters,
                             currentSpeed: speed, speedDate: speedDate, currentHR: nil, units: .metric, now: now)
        }
        var pace: WorkoutLiveStat { live.pace }
        var paceTrace: PaceTrace? { live.paceTrace }
    }

    static func stats(_ second: Int = 210, varying: Bool = false) -> Fixture {
        let session = ActiveSession(startedAt: start, kind: .walkRun, resumedAt: start,
                                    plan: plan, options: WorkoutOptions(mode: .outdoor))
        var capture = WorkoutCapture(mode: .outdoor, startedAt: start, finishedAt: at(Double(second)),
                                     recordedSeconds: Double(second))
        for tick in 0...second {
            let time = Double(tick)
            let base = tick <= 120 ? 2.5 : tick <= 150 ? 1.5 : 3.125
            let meters = varying ? base + 0.31 * sin(time * 0.15) + 0.11 * cos(time * 0.41) : base
            if tick > 0 { capture.distanceMeters += meters }
            capture.points.append(RoutePoint(latitude: 40, longitude: capture.distanceMeters / 85000, accuracy: 3,
                                             date: at(time), elapsed: time, segment: 0,
                                             phase: session.phase(at: at(time)).0.title,
                                             cumulativeDistanceMeters: capture.distanceMeters))
        }
        return Fixture(session: session, capture: capture, date: at(Double(second)), now: at(Double(second)))
    }

    @Test static func activePaceStartsFreshAtEachPhase() {
        #expect(stats(119).pace.value == "06:40")
        #expect(stats(120).pace.value == "—")
        #expect(stats(121).pace.value == "11:07")
        #expect(stats(150).pace.value == "—")
        #expect(stats(151).pace.value == "05:20")
        var crossed = stats(150)
        crossed.date = at(149.9)
        #expect(crossed.pace.value == "—")
    }

    @Test static func comparesOnlyTheSameTimeInTheSameKindOfEffort() throws {
        var live = stats(195)
        let trace = try #require(live.paceTrace)
        #expect(trace.speed == 3.125 && trace.reference == 2.5)
        #expect(trace.difference(units: .metric) == -80)
        #expect(trace.difference(units: .imperial) == -129)
        #expect(live.pace.value == "05:20")
        // Changing later data in the earlier jog cannot affect the comparison at 45 seconds.
        live.capture.points.removeSubrange(46..<120)
        #expect(live.paceTrace?.reference == 2.5)
        live.session.plan?.phases[0].intensity = .hard
        #expect(live.paceTrace?.reference == nil)
        #expect(live.paceTrace?.speed == 3.125)
    }

    @Test static func firstRepeatAndShortWindowsNeverInventAPreviousPace() {
        #expect(stats(12).paceTrace == nil)
        #expect(stats(40).paceTrace?.reference == nil)
        #expect(stats(164).paceTrace == nil)
        #expect(stats(210).paceTrace?.current.count == 46)
        #expect(stats(245).paceTrace?.current.count == 61)
        #expect(stats(259).paceTrace != nil)
        #expect(stats(260).paceTrace == nil)
        #expect(stats(300).paceTrace == nil)
    }

    @Test static func speedFallbackBelongsToTheNewPhaseAndNeverDrawsAComparison() {
        var item = stats(150)
        item.speed = 2.5
        item.speedDate = at(149.9)
        #expect(item.pace.value == "—")
        item.speedDate = at(150)
        #expect(item.pace.value == "06:40")
        #expect(item.paceTrace == nil)
        item.speed = 0.1
        #expect(item.pace.value == "—")
        item.speed = 2.5
        item.now = at(166)
        #expect(item.pace.value == "—")
    }

    @Test static func fractionalFixesAreAlignedWithTheSameSliceOfThePreviousJog() throws {
        var item = stats(210)
        item.capture.points[210].elapsed += 0.25
        item.capture.points[210].date = at(210.25)
        item.capture.points[210].cumulativeDistanceMeters = item.capture.distanceMeters + 0.25 * 3.125
        item.now = at(210.3)
        let trace = try #require(item.paceTrace)
        #expect(trace.speed == 3.125)
        #expect(trace.reference == 2.5)
        let first = item.pace.value
        item.now = at(215)
        #expect(item.pace.value == first)
    }

    @Test static func signalLossBreaksTheLineAndResetsRollingPace() throws {
        var live = stats()
        live.capture.points[210].segment = 1
        #expect(live.paceTrace == nil)
        #expect(live.pace.value == "—")
        live = stats()
        live.capture.points.removeSubrange(174...190)
        let trace = try #require(live.paceTrace)
        #expect(trace.current.contains(where: { $0 == nil }))
        #expect(trace.speed == 3.125)
        live.capture.points.removeSubrange(180...)
        live.now = at(240)
        #expect(live.pace.value == "—")
        #expect(live.paceTrace == nil)
    }

    @Test static func rejectsPausesAndWaitsForEnoughNewFixes() {
        var live = stats()
        live.session.accumulated = 205
        live.session.resumedAt = nil
        #expect(live.paceTrace == nil && live.pace.value == "—")
        live.session.resumedAt = at(205)
        #expect(live.paceTrace == nil)
        live.session.accumulated = 180
        live.session.resumedAt = at(180)
        #expect(live.paceTrace != nil)
        live.session.autoPaused = true
        #expect(live.paceTrace == nil)
        live.session.autoPaused = false
        live.session.options?.mode = .indoor
        #expect(live.paceTrace == nil)
    }

    @Test static func missingAndImplausibleDistanceStayBlank() {
        for distance in [Double.nan, -1, .infinity, 50000] {
            var live = stats()
            live.capture.points[204].cumulativeDistanceMeters = distance
            #expect(live.paceTrace == nil)
        }
        var live = stats()
        live.capture.points[54].cumulativeDistanceMeters = nil
        #expect(live.paceTrace?.reference == nil)
        #expect(live.paceTrace?.speed == 3.125)
    }

    @Test static func replayUsesOriginalFixTimesAndHonorsEditedDistance() throws {
        let live = stats(270)
        let capture = live.capture
        let training = TrainingFeedback(stage: 1, plannedSeconds: plan.totalSeconds, plan: plan)
        var record = WorkoutRecord(date: start, title: plan.title, seconds: 270, effort: .moderate,
                                   capture: capture, training: training)
        let replay = try #require(WorkoutReplay(workout: record, capture: capture))
        #expect(replay.paceTrace(at: 210)?.difference(units: .metric) == -80)
        #expect(replay.paceTrace(at: 210)?.current == stats().paceTrace?.current)
        #expect(replay.paceTrace(at: 150) == nil)
        record.distanceWasEdited = true
        let edited = try #require(WorkoutReplay(workout: record, capture: capture))
        #expect(edited.paceTrace(at: 210) == nil)
    }

    @MainActor @Test static func paceFocusLayouts() throws {
        let live = stats(239, varying: true).live
        let trace = try #require(live.paceTrace)
        for size in [DynamicTypeSize.large, .accessibility3] {
            let view = VStack(spacing: 24) {
                WorkoutLiveTitle(session: live.session, date: live.date)
                WorkoutSessionBar(session: live.session, date: live.date, pace: trace, units: live.units)
                WorkoutPhaseHero(session: live.session, date: live.date, focus: live.pace,
                                 paceDifference: trace.difference(units: live.units))
            }
            .padding(20).frame(width: 375).fixedSize(horizontal: false, vertical: true)
            .emberScreen().environment(\.colorScheme, .dark).dynamicTypeSize(size)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 2
            let image = try #require(renderer.uiImage)
            #expect(image.size.width == 375)
            let png = try #require(image.pngData())
            Attachment.record(png, named: size.isAccessibilitySize ? "EleRun-Pace-Large.png" : "EleRun-Pace.png")
        }
    }
}
