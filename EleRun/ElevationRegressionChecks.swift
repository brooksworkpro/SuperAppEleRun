#if DEBUG
import CoreLocation
import Foundation

/// Pure in-memory regression checks. No journal, preferences, permissions or sensors.
@MainActor
enum ElevationRegressionChecks {
    static func run() {
        for stressed in [false, true] {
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
            precondition(tracker.totals == once, "Flushing twice must not count twice")
            recorder.finishElevation()
            checkLoop(tracker.totals, label: "tracker stressed=\(stressed)")
            guard let totals = recorder.capture.elevationTotals else { preconditionFailure("Missing totals") }
            checkLoop(totals, label: "recorder stressed=\(stressed)")
            precondition(recorder.capture.gaps == 0, "An intentional pause must not become a quality gap")

            var old = recorder.capture
            old.ascentMeters = 15
            old.elevationTotals = RecordedElevation(ascentMeters: 15, descentMeters: 0,
                                                    observedDistanceMeters: totals.observedDistanceMeters)
            let unchanged = old
            let display = WorkoutElevation(capture: old, forDisplay: true)
            precondition(abs((display.ascent ?? -100) - 15) <= 10)
            precondition(abs((display.descent ?? -100) - 15) <= 10)
            precondition(old == unchanged, "Display repair must not rewrite saved data")
            precondition(WorkoutElevation(capture: old).descent == 0, "Training must retain saved totals")
            old.elevationTotals = nil
            precondition((WorkoutElevation(capture: old, forDisplay: true).descent ?? 0) > 5)
            NSLog("Elevation loop passed (%@): gain %.2f loss %.2f", stressed ? "stressed" : "clean",
                  totals.ascentMeters, totals.descentMeters ?? -1)
        }
        checkEdges()
        NSLog("Elevation regression checks passed: loop, noise, 4–10m accuracy, resume, step, rejected accuracy, display-only legacy repair and edge flush")
    }

    private static func checkLoop(_ totals: RecordedElevation, label: String) {
        precondition(totals.ascentMeters > 5 && abs(totals.ascentMeters - 15) <= 10, label + " ascent")
        guard let down = totals.descentMeters else { preconditionFailure(label + " missing loss") }
        precondition(down > 5 && abs(down - 15) <= 10, label + " descent")
    }

    private static func checkEdges() {
        var tracker = RouteElevationTracker()
        let points = Array(loop(stressed: false).prefix(4))
        for point in points { tracker.accept(point) }
        precondition(tracker.totals.observedDistanceMeters == 0)
        tracker.gap()
        precondition(tracker.totals.observedDistanceMeters > 0, "Short-segment edge fixes must flush")
        let prior = tracker.totals
        tracker.gap()
        precondition(tracker.totals == prior)
        var recorder = RouteRecorder(capture: WorkoutCapture(mode: .outdoor,
            elevationTotals: RecordedElevation(ascentMeters: 0, descentMeters: nil)))
        for var point in loop(stressed: false) {
            point.altitude = 115 - min(15, point.elapsed / 20)
            recorder.accept(location(point), elapsed: point.elapsed, phase: point.phase)
        }
        recorder.finishElevation()
        precondition((recorder.capture.elevationTotals?.descentMeters ?? 0) > 5,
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
#endif
