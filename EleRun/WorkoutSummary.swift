import SwiftUI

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

struct CompletedWorkoutCardDetails: View {
    let workout: WorkoutRecord
    let units: RunUnits
    var body: some View {
        let reading = WorkoutDistanceReading(kilometers: workout.completedDistanceKM, units: units)
        HStack(alignment: .top, spacing: 16) {
            MetricTile(title: "Distance", value: reading.value, unit: reading.unit)
            MetricTile(title: "Active time", value: WorkoutRecord.clock(workout.seconds), unit: "min:sec")
        }
    }
}
