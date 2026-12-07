import SwiftUI

enum RunnerAppearancePreview: Identifiable {
    case pose(RunnerPose)
    var id: String { switch self { case .pose(let pose): "pose-\(pose.id)" } }
}

struct RunnerAppearancePreviewView: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let preview: RunnerAppearancePreview
    private var pose: RunnerPose { switch preview { case .pose(let pose): pose } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    RunnerStage(pose: pose.id).frame(height: 270)
                    Text(pose.name).font(.largeTitle.bold())
                    Label("Preview · not yet unlocked", systemImage: "eye").foregroundStyle(RunStyle.secondaryText)
                    Text("\(RunnerUnlockPath.caption(pose.id)). Earlier steps unlock first.").font(.headline)
                    ProgressView(value: progress).tint(RunStyle.primaryText)
                    Text("Your current choices stay in place. This preview does not change your training or unlock the item.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    Text("Level \(store.level) · \(store.levelName)").font(.caption).foregroundStyle(.secondary)
                    PrimaryButton(title: "Done", symbol: "checkmark") { dismiss() }
                }.padding(24)
            }.emberScreen().navigationTitle("Preview").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .topBarLeading) { AppBackButton() } }
        }
    }
    private var progress: Double {
        guard let step = RunnerUnlockPath.step(pose.id) else { return 1 }
        return min(1, Double(store.runnerActivity[.workouts]) / Double(step.activityDays))
    }
}
