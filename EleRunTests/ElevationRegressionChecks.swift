import CoreLocation
import Foundation
import Testing
@testable import EleRun

/// In-memory tests of climbing totals: loop, noise, 4–10 m accuracy, resume, step, rejected
/// accuracy, display-only legacy repair and edge flush. No journal, permissions or sensors.
@MainActor
@Suite("Elevation")
enum ElevationRegressionChecks {
    @Test(arguments: [false, true])
    static func loopTotals(stressed: Bool) throws {
        let points = loop(stressed: stressed)
        var tracker = RouteElevationTracker()
        var recorder = RouteRecorder(capture: WorkoutCapture(mode: .outdoor))
        for (index, point) in points.enumerated() {
            if stressed && index == 250 {
                tracker.gap()
                recorder.gap(qualityIssue: false)
                var checkpoint = recorder.capture
                // Reproduce a legacy checkpoint that has no elevation totals.
                checkpoint.elevationTotals = nil
                recorder = RouteRecorder(capture: checkpoint)
            }
            tracker.accept(point)
            recorder.accept(location(point), elapsed: point.elapsed, phase: point.phase)
        }
        tracker.flush()
        let once = tracker.totals
        tracker.flush()
        #expect(tracker.totals == once, "Flushing twice must not count twice")
        recorder.finishElevation()
        try checkLoop(tracker.totals, label: "tracker stressed=\(stressed)")
        let totals = try #require(recorder.capture.elevationTotals, "Missing totals")
        try checkLoop(totals, label: "recorder stressed=\(stressed)")
        #expect(recorder.capture.gaps == 0, "An intentional pause must not become a quality gap")

        var old = recorder.capture
        old.ascentMeters = 15
        old.elevationTotals = RecordedElevation(ascentMeters: 15, descentMeters: 0,
                                                observedDistanceMeters: totals.observedDistanceMeters)
        let unchanged = old
        let display = WorkoutElevation(capture: old, forDisplay: true)
        #expect(abs((display.ascent ?? -100) - 15) <= 10)
        #expect(abs((display.descent ?? -100) - 15) <= 10)
        #expect(old == unchanged, "Display repair must not rewrite saved data")
        #expect(WorkoutElevation(capture: old).descent == 0, "Training must retain saved totals")
        old.elevationTotals = nil
        #expect((WorkoutElevation(capture: old, forDisplay: true).descent ?? 0) > 5)
    }

    private static func checkLoop(_ totals: RecordedElevation, label: String) throws {
        #expect(totals.ascentMeters > 5 && abs(totals.ascentMeters - 15) <= 10, "\(label) ascent")
        let down = try #require(totals.descentMeters, "\(label) missing loss")
        #expect(down > 5 && abs(down - 15) <= 10, "\(label) descent")
    }

    @Test static func edgeFixesFlush() {
        var tracker = RouteElevationTracker()
        let points = Array(loop(stressed: false).prefix(4))
        for point in points { tracker.accept(point) }
        #expect(tracker.totals.observedDistanceMeters == 0)
        tracker.gap()
        #expect(tracker.totals.observedDistanceMeters > 0, "Short-segment edge fixes must flush")
        let prior = tracker.totals
        tracker.gap()
        #expect(tracker.totals == prior)
        var recorder = RouteRecorder(capture: WorkoutCapture(mode: .outdoor,
            elevationTotals: RecordedElevation(ascentMeters: 0, descentMeters: nil)))
        for var point in loop(stressed: false) {
            point.altitude = 115 - min(15, point.elapsed / 20)
            recorder.accept(location(point), elapsed: point.elapsed, phase: point.phase)
        }
        recorder.finishElevation()
        #expect((recorder.capture.elevationTotals?.descentMeters ?? 0) > 5,
                     "Nil descent in existing totals must not prevent future loss")
    }

    private static func loop(stressed: Bool) -> [RoutePoint] {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        return (0...500).map { index in
            let height: Double
            if index < 150 { height = Double(index) / 10 }
            else if index < 250 { height = 15 }
            else { height = max(0, 15 - Double(index - 250) / 10) }
            let noise = stressed ? [0.0, 0.4, -0.3, 0.2, -0.4][index % 5] : 0
            let step = stressed && index >= 200 ? 60.0 : 0
            let accuracy = stressed ? (index == 225 || index == 226 ? 16.0 : Double(4 + index % 7)) : 4
            return RoutePoint(latitude: 40 + Double(index) * 3 / 111_000, longitude: -75,
                altitude: 100 + height + noise + step, accuracy: 4,
                date: start.addingTimeInterval(Double(index) * 2), elapsed: Double(index) * 2,
                speed: 1.5, segment: stressed && index >= 250 ? 1 : 0, phase: "walk",
                cumulativeDistanceMeters: Double(index) * 3, verticalAccuracy: accuracy)
        }
    }

    private static func location(_ point: RoutePoint) -> CLLocation {
        CLLocation(coordinate: point.coordinate, altitude: point.altitude ?? 0,
            horizontalAccuracy: point.accuracy, verticalAccuracy: point.verticalAccuracy ?? -1,
            course: 0, courseAccuracy: 1, speed: 1.5, speedAccuracy: 0.2, timestamp: point.date)
    }
}
