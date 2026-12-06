import SwiftUI

enum RunnerAppearancePreview: Identifiable {
    case pose(RunnerPose), theme(AppColorway)
    var id: String {
        switch self {
        case .pose(let pose): "pose-\(pose.id)"
        case .theme(let theme): "theme-\(theme.id)"
        }
    }
}

struct RunnerAppearancePreviewView: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let preview: RunnerAppearancePreview

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    previewArt
                    Text(title).font(.largeTitle.bold())
                    Label("Preview · not yet unlocked", systemImage: "eye").foregroundStyle(RunStyle.secondaryText)
                    Text(requirement).font(.headline)
                    SwiftUI.ProgressView(value: progress).tint(previewColor)
                    Text("Your current choices stay in place. This preview does not change your training or unlock the item.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    Text("Level \(store.level) · \(store.levelName)").font(.caption).foregroundStyle(.secondary)
                    PrimaryButton(title: "Done", symbol: "checkmark") { dismiss() }
                }.padding(24)
            }.emberScreen().navigationTitle("Preview").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .topBarLeading) { AppBackButton() } }
        }
    }
    @ViewBuilder private var previewArt: some View {
        switch preview {
        case .pose(let pose): RunnerStage(pose: pose.id).frame(height: 270)
        case .theme(let theme):
            VStack(spacing: 18) {
                RunnerStage().frame(height: 210)
                HStack {
                    Label("Today’s workout", systemImage: "figure.run").font(.headline)
                    Spacer()
                    Image(systemName: "play.circle.fill").font(.largeTitle)
                }.foregroundStyle(Contrast.ratio(theme.hex, 0x0B0B0C) >= Contrast.ratio(theme.hex, 0xFFFFFF)
                    ? Color(hex: 0x0B0B0C) : .white)
                    .padding(Space.x16)
                    .background(theme.color, in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
                SwiftUI.ProgressView(value: 0.65).tint(theme.color)
            }.emberCard()
        }
    }
    private var previewColor: Color {
        switch preview { case .pose: RunStyle.primaryText; case .theme(let theme): theme.color }
    }
    private var title: String {
        switch preview { case .pose(let p): p.name; case .theme(let t): t.name }
    }
    private var requirement: String {
        let id: String
        switch preview { case .pose(let p): id = p.id; case .theme(let t): id = t.id }
        return "\(RunnerUnlockPath.caption(id)). Earlier steps unlock first."
    }
    private var progress: Double {
        let id: String
        switch preview { case .pose(let p): id = p.id; case .theme(let t): id = t.id }
        guard let step = RunnerUnlockPath.step(id) else { return 1 }
        return min(1, Double(store.runnerActivity[.workouts]) / Double(step.activityDays))
    }
}
