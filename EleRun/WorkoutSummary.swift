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

struct WorkoutClockTimes: View {
    let workout: WorkoutRecord
    var includesDate = true

    var body: some View {
        Group {
            if includesDate {
                LabeledContent("Date", value: workout.date.formatted(date: .abbreviated, time: .omitted))
                    .accessibilityIdentifier("workout.date")
            }
            LabeledContent("Start time", value: workout.date.formatted(date: .omitted, time: .shortened))
                .accessibilityIdentifier("workout.startTime")
            LabeledContent("End time", value: endTime)
                .accessibilityIdentifier("workout.endTime")
            LabeledContent("Total time", value: WorkoutRecord.clock(workout.completedTotalSeconds))
                .accessibilityIdentifier("workout.totalTime")
        }
        .monospacedDigit()
    }

    private var endTime: String {
        guard let end = workout.completedEndDate else { return "—" }
        let sameDay = Calendar.current.isDate(end, inSameDayAs: workout.date)
        return end.formatted(date: sameDay ? .omitted : .abbreviated, time: .shortened)
    }
}

struct CompletedWorkoutMetrics: View {
    let workout: WorkoutRecord
    let units: RunUnits
    var body: some View {
        WorkoutClockTimes(workout: workout)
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
        let reading = WorkoutDistanceReading(kilometers: workout.completedDistanceKM, units: units)
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 16) {
                MetricTile(title: "Distance", value: reading.value, unit: reading.unit)
                MetricTile(title: "Active time", value: WorkoutRecord.clock(workout.seconds), unit: "min:sec")
            }
            if let alternate = reading.alternate { Text(alternate).font(.caption).foregroundStyle(.secondary) }
            if let km = workout.completedDistanceKM, km > 0 {
                Text("Avg pace · \(workout.pace(units: units))").font(.caption).foregroundStyle(.secondary)
            }
            if includesClimbingSummary, let capture = workout.capture,
               let summary = WorkoutElevation(capture: capture).summary(units: units) {
                Text(summary).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}
