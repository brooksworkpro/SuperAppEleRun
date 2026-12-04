import SwiftUI

/// The same existing activity-day requirement, shown in Awards and the customizer.
struct RunnerUnlockProgress: View {
    @Environment(EleRunStore.self) private var store

    var body: some View {
        if let next = store.nextRunnerUnlock {
            let days = min(store.runnerActivity[.workouts], next.activityDays)
            VStack(alignment: .leading, spacing: 8) {
                Text("Next: \(next.name)").font(.subheadline.weight(.semibold))
                SwiftUI.ProgressView(value: Double(days), total: Double(next.activityDays))
                    .tint(RunStyle.orange)
                Text("\(days)/\(next.activityDays) activity days")
                    .font(.caption).monospacedDigit().foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Next: \(next.name), \(days) of \(next.activityDays) activity days")
        }
    }
}
