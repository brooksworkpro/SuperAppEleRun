import SwiftUI

/// An interval session's time in the heart rate target for each effort, from recorded readings
/// only. Hidden when no effort has a reading.
struct EffortHeartRateRows: View {
    let capture: WorkoutCapture
    let phases: [WorkoutPhase]
    let target: ClosedRange<Int>

    var body: some View {
        let efforts = LiveHeartRate.efforts(capture, phases: phases, target: target)
        if efforts.contains(where: { $0.covered > 0 }) {
            VStack(alignment: .leading, spacing: Space.x8) {
                Text("Time in heart rate target").font(RunType.subheadline.weight(.semibold))
                ForEach(efforts) { effort in
                    LabeledContent("Effort \(effort.number)",
                                   value: effort.covered > 0
                                       ? "\(WorkoutRecord.clock(effort.inRange.rounded())) of \(WorkoutRecord.clock(effort.seconds.rounded()))"
                                       : "No readings")
                        .font(RunType.subheadline).monospacedDigit()
                }
                Text("Target \(target.lowerBound)–\(target.upperBound) bpm, 85–95% of your estimated maximum heart rate. Time more than 10 seconds after a reading isn’t counted.")
                    .font(RunType.caption).foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("workout.effortHeartRate")
        }
    }
}
