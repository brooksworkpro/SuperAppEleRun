import SwiftUI

struct WorkoutElevation {
    let ascent: Double?
    let descent: Double?

    init(capture: WorkoutCapture) {
        // Altitudes were already quality-filtered when recorded. Never bridge a pause or GPS gap.
        var anchor: RoutePoint?
        var lastPoint: RoutePoint?
        var down = 0.0
        var hasPair = false
        for point in capture.points {
            defer { lastPoint = point }
            guard let altitude = point.altitude, altitude.isFinite else { anchor = nil; continue }
            guard let prior = anchor, prior.segment == point.segment,
                  let lastPoint, point.date > lastPoint.date,
                  point.date.timeIntervalSince(lastPoint.date) <= 15,
                  let previous = prior.altitude else { anchor = point; continue }
            hasPair = true
            let change = altitude - previous
            // Same three-meter noise floor as the existing ascent recorder.
            if change <= -3 { down -= change; anchor = point }
            else if change >= 3 { anchor = point }
        }
        ascent = capture.ascentMeters.isFinite && (capture.ascentMeters > 0 || hasPair)
            ? max(0, capture.ascentMeters) : nil
        descent = hasPair ? down : nil
    }

    func summary(units: RunUnits) -> String? {
        // A presentation cutoff only, not an effort classification or training adjustment.
        guard let ascent, ascent >= 30 else { return nil }
        return "Includes \(units.elevation(ascent)) of climbing."
    }
    func detail(units: RunUnits) -> String? {
        var pieces: [String] = []
        if let ascent { pieces.append("↑ \(units.elevation(ascent))") }
        if let descent { pieces.append("↓ \(units.elevation(descent))") }
        return pieces.isEmpty ? nil : pieces.joined(separator: " · ")
    }
}

struct CompletedWorkoutMetrics: View {
    let workout: WorkoutRecord
    let units: RunUnits
    var body: some View {
        LabeledContent("Active time", value: WorkoutRecord.clock(workout.seconds))
        LabeledContent("Total distance", value: units.completedDistance(workout.completedDistanceKM))
            .accessibilityIdentifier("workout.completedDistance")
        if let km = workout.completedDistanceKM, km > 0 {
            LabeledContent("Average pace", value: workout.pace(units: units))
        }
        if let capture = workout.capture {
            let elevation = WorkoutElevation(capture: capture)
            if let ascent = elevation.ascent {
                LabeledContent("Estimated ascent", value: units.elevation(ascent))
            }
            if let descent = elevation.descent {
                LabeledContent("Estimated descent", value: units.elevation(descent))
            }
        }
    }
}

struct CompletedWorkoutCardDetails: View {
    let workout: WorkoutRecord
    let units: RunUnits
    var includesClimbingSummary = true
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(units.completedDistance(workout.completedDistanceKM)).font(.subheadline.weight(.semibold))
            if let km = workout.completedDistanceKM, km > 0 {
                Text(workout.pace(units: units)).font(.caption).foregroundStyle(.secondary)
            }
            if includesClimbingSummary, let capture = workout.capture,
               let summary = WorkoutElevation(capture: capture).summary(units: units) {
                Text(summary).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}
