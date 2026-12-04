import SwiftUI

struct WorkoutElevationMetrics: View {
    let capture: WorkoutCapture
    let units: RunUnits

    var body: some View {
        if capture.mode == .outdoor {
            let elevation = WorkoutElevation(capture: capture)
            LabeledContent("Elevation gain (GPS)", value: elevation.ascent.map { units.elevation($0) } ?? "—")
                .accessibilityIdentifier("workout.elevationGain")
            LabeledContent("Elevation loss (GPS)", value: elevation.descent.map { units.elevation($0) } ?? "—")
                .accessibilityIdentifier("workout.elevationLoss")
        }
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
            WorkoutElevationMetrics(capture: capture, units: units)
        }
        if let terrain = workout.terrainEffortKM {
            LabeledContent("Terrain effort", value: units.terrainEffort(terrain))
                .accessibilityIdentifier("workout.terrainEffort")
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
