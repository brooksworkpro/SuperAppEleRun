import SwiftUI

/// The same existing activity-day requirement, shown in Awards and the customizer.
struct RunnerUnlockProgress: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        if let next = store.nextRunnerUnlock {
            let days = min(store.runnerActivity[.workouts], next.activityDays)
            VStack(alignment: .leading, spacing: 12) {
                Eyebrow(text: "Next unlock")
                Text(next.name).font(.headline)
                SwiftUI.ProgressView(value: Double(days), total: Double(next.activityDays))
                    .tint(RunStyle.orange).scaleEffect(x: 1, y: 1.6).padding(.vertical, 3)
                Text("\(days)/\(next.activityDays) activity days")
                    .font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(.secondary)
            }
            .padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(RunStyle.raised(scheme).opacity(0.65), in: RoundedRectangle(cornerRadius: 16))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Next: \(next.name), \(days) of \(next.activityDays) activity days")
        }
    }
}
