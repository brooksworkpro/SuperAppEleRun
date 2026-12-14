import SwiftUI

struct WorkoutHeartRateDetails: View {
    let capture: WorkoutCapture?
    let healthConnected: Bool
    let isChecking: Bool
    var checkAgain: (() -> Void)?

    private var canCheck: Bool {
        healthConnected && capture.flatMap(WorkoutHeartRateWindow.init) != nil && checkAgain != nil
    }

    var body: some View {
        let heartRate = WorkoutHeartRate(capture: capture)
        if !heartRate.hasFullCoverage {
            if let average = heartRate.average {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Heart rate · avg \(Int(average.rounded())) bpm · \(heartRate.count) \(heartRate.count == 1 ? "reading" : "readings")")
                        .accessibilityIdentifier("workout.partialHeartRate")
                    Text(heartRate.live
                         ? "Your heart rate sensor sent readings for only part of this workout."
                         : "Your Apple Watch checked your heart rate only a few times. Start a workout on your watch too for full heart rate.")
                        .font(RunType.caption).foregroundStyle(.secondary)
                    if canCheck { checkButton }
                }
            } else if canCheck {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Heart rate —").accessibilityIdentifier("workout.missingHeartRate")
                    Text("Apple Watch readings can take a few minutes to reach your iPhone.")
                        .font(RunType.caption).foregroundStyle(.secondary)
                    checkButton
                }
            }
        }
    }

    private var checkButton: some View {
        Button {
            checkAgain?()
        } label: {
            HStack(spacing: 8) {
                if isChecking { ProgressView() }
                Text(isChecking ? "Checking…" : "Check again")
            }
        }
        .buttonStyle(SecondaryButtonStyle()).disabled(isChecking)
        .accessibilityIdentifier("workout.checkHeartRate")
        .accessibilityHint("Checks Apple Health for heart rate readings recorded during this workout.")
    }
}
