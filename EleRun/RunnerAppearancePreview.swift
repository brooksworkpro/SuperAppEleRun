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
                    Label("Preview · not yet unlocked", systemImage: "eye").foregroundStyle(accent)
                    Text(requirement).font(.headline)
                    Text("Your current choices stay in place. This preview does not change your training or unlock the item.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    SwiftUI.ProgressView(value: progress).tint(accent)
                    Text("Level \(store.level) · \(store.levelName)").font(.caption).foregroundStyle(.secondary)
                    Button("Done") { dismiss() }.buttonStyle(.borderedProminent).tint(accent)
                }.padding(24)
            }.navigationTitle("Preview").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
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
                }.foregroundStyle(theme.color).padding(18)
                    .background(theme.color.opacity(0.12), in: RoundedRectangle(cornerRadius: 22))
                SwiftUI.ProgressView(value: 0.65).tint(theme.color)
            }.padding(16).background(theme.color.opacity(0.05), in: RoundedRectangle(cornerRadius: 28))
        }
    }
    private var title: String {
        switch preview { case .pose(let p): p.name; case .theme(let t): t.name }
    }
    private var accent: Color {
        switch preview { case .pose: RunStyle.orange; case .theme(let t): t.color }
    }
    private var requirement: String {
        switch preview {
        case .pose(let p): p.label(units: store.preferences.units)
        case .theme(let t): "Unlocks at Level \(t.level)"
        }
    }
    private var progress: Double {
        switch preview {
        case .pose(let p):
            if p.requires5K { return min(1, (store.workouts.compactMap(\.distanceKM).max() ?? 0) / 5) }
            return min(1, Double(store.level) / Double(p.level))
        case .theme(let t): return min(1, Double(store.level) / Double(t.level))
        }
    }
}
