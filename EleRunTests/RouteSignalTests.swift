import CoreLocation
import Foundation
import Testing
@testable import EleRun

/// Standing still with good GPS is not lost GPS. The iPhone recorder is tested directly; the
/// Watch recorder uses the same RouteSignal. In memory: real fixes need a device.
@MainActor
@Suite("GPS signal")
enum RouteSignalTests {
    private static let start = Date(timeIntervalSince1970: 1_780_000_000)

    private static func fix(_ second: Double, _ meters: Double, height: Double = 100, speed: Double = 1.4) -> CLLocation {
        CLLocation(coordinate: .init(latitude: 35 + meters / 111_195, longitude: -78), altitude: height,
                   horizontalAccuracy: 5, verticalAccuracy: 4, course: 0, courseAccuracy: 5,
                   speed: speed, speedAccuracy: 0.3, timestamp: start.addingTimeInterval(second))
    }

    /// A walk north with one fix a second.
    @MainActor private struct Walk {
        var recorder = RouteRecorder(capture: WorkoutCapture(mode: .outdoor))
        var second = 0.0
        var meters = 0.0
        var height = 100.0
        var capture: WorkoutCapture { recorder.capture }

        mutating func go(_ seconds: Int, speed: Double = 1.4, climb: Double = 0, fixes: Bool = true) {
            for _ in 0..<seconds {
                second += 1
                meters += speed
                height += climb
                guard fixes else { continue }
                recorder.accept(RouteSignalTests.fix(second, meters, height: height, speed: speed), elapsed: second, phase: "Walk")
            }
        }
    }

    @Test(arguments: [12, 20, 40, 300])
    static func aStopWithGoodGPSIsNotAGap(seconds: Int) {
        var walk = Walk()
        walk.go(120)
        walk.go(seconds, speed: 0)
        walk.go(120)
        #expect(walk.capture.gaps == 0)
        #expect(Set(walk.capture.points.map(\.segment)).count == 1, "One unbroken route")
        #expect(abs(walk.capture.distanceMeters - 336) < 10)
    }

    @Test static func lostGPSStillCountsAndIsNeverBridged() {
        var walk = Walk()
        walk.go(120)
        walk.go(10, fixes: false)
        walk.go(20)
        #expect(walk.capture.gaps == 0, "A short silence isn't lost GPS")
        let before = walk.capture.distanceMeters
        walk.go(50, fixes: false)
        walk.go(100)
        #expect(walk.capture.gaps == 1)
        #expect(abs(walk.capture.distanceMeters - before - 140) < 10, "The 70 m without GPS stay out")
    }

    @Test static func aJumpAfterAStopIsNotDistance() {
        var walk = Walk()
        walk.go(120)
        walk.go(60, speed: 0)
        let before = walk.capture.distanceMeters
        walk.recorder.accept(fix(walk.second + 1, walk.meters + 100, speed: 0), elapsed: walk.second + 1, phase: "Walk")
        #expect(walk.capture.distanceMeters == before, "100 m in a second, even though the anchor is a minute old")
        #expect(walk.capture.gaps == 1)
    }

    /// Location refused before the workout, then allowed in Settings: GPS starts without a pause and resume.
    @Test static func gpsStartsOnceLocationIsAllowed() {
        #expect(WorkoutGPS.canStart(afterRefusal: true, now: .authorizedWhenInUse))
        #expect(WorkoutGPS.canStart(afterRefusal: true, now: .notDetermined), "Ask Next Time asks again")
        #expect(!WorkoutGPS.canStart(afterRefusal: true, now: .denied))
        #expect(!WorkoutGPS.canStart(afterRefusal: true, now: .restricted))
        #expect(!WorkoutGPS.canStart(afterRefusal: false, now: .authorizedWhenInUse), "Running GPS is left alone")
    }

    /// Finishing setup stops a workout that never started. Creating its motion sensors there made
    /// iOS ask for Motion access on top of the first cardio age.
    @MainActor @Test static func motionSensorsWaitForAWorkout() {
        let motion = WorkoutMotion()
        motion.stop()
        motion.refresh()
        #expect(motion.sensors == nil)
    }

    /// iOS reports a still phone once, then sends nothing until it moves again.
    @Test static func silenceWhileThePhoneIsStillIsNotLostGPS() {
        var walk = Walk()
        walk.go(120)
        walk.go(5, speed: 0)
        walk.recorder.standstill()
        walk.go(90, speed: 0, fixes: false)
        walk.go(120)
        #expect(walk.capture.gaps == 0)
        #expect(abs(walk.capture.distanceMeters - 336) < 10)
        walk.go(50, fixes: false)
        walk.go(5)
        #expect(walk.capture.gaps == 1, "Only the silence right after a standstill is excused")
    }

    @Test static func aStopKeepsTheClimbSoFar() {
        func climb(stop: Int) -> WorkoutCapture {
            var walk = Walk()
            for _ in 0..<4 {
                walk.go(150, climb: 0.02)
                walk.go(stop, speed: 0)
            }
            walk.recorder.finishElevation()
            return walk.capture
        }
        let steady = climb(stop: 0).ascentMeters
        let stops = climb(stop: 40)
        #expect(steady >= 8)
        #expect(abs(stops.ascentMeters - steady) <= 4, "A gentle climb survives stops at crossings")
        // With no descent the summary and the mountain read the route again. Same answer.
        #expect(stops.elevationTotals?.descentMeters == 0)
        #expect(abs((WorkoutElevation(capture: stops, forDisplay: true).ascent ?? 0) - stops.ascentMeters) < 0.5)
    }

    @Test static func oneRuleForBothRecorders() {
        let anchor = fix(0, 0)
        var signal = RouteSignal()
        #expect(signal.check(fix(1, 1), from: anchor) == .follows)
        #expect(signal.check(fix(1, 1), from: anchor) == .older)
        for second in 2...60 { #expect(signal.check(fix(Double(second), 1, speed: 0), from: anchor) == .follows) }
        #expect(signal.check(fix(61, 90), from: anchor) == .jumped)
        #expect(signal.check(fix(75, 2), from: anchor) == .follows)
        #expect(signal.check(fix(91, 3), from: anchor) == .lost)
        signal.reset()
        #expect(signal.check(fix(16, 3), from: anchor) == .lost)
    }
}
