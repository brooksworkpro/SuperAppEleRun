import SwiftUI

struct RunnerRewardDetail: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    let item: RunnerReward
    private var owned: Bool { store.runnerVault.owns(item) }
    private var equipped: Bool { store.runnerVault.selection(item.slot).id == item.id }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    RunnerStage(preview: item).frame(height: 270)
                    VStack(alignment: .leading, spacing: 10) {
                        Text(item.name).font(.largeTitle.bold())
                        Text(owned ? (equipped ? "Wearing" : "Ready to wear") : "Preview · not yet unlocked")
                            .font(.subheadline.weight(.semibold)).foregroundStyle(RunStyle.orange)
                        Text(item.description).font(.subheadline).foregroundStyle(.secondary).lineSpacing(4)
                    }
                    if !item.starter {
                        RunnerProgressRows(item: item, activity: store.runnerActivity)
                        Text(owned ? "Yours to keep, even when you take time off." : "\(RunnerUnlockPath.caption(item.id)). Earlier steps must unlock first. One activity day is a saved walk or run of at least 10 minutes, with one credit per day. There’s no deadline.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    Text("Earned solid colors work on every part. The custom wheel unlocks last, after all earlier steps.")
                        .font(.caption).foregroundStyle(.secondary)
                    action
                }.padding(24).padding(.bottom, 20)
            }.background(RunStyle.canvas(scheme)).navigationTitle("Your runner").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
        }
    }
    private var action: some View {
        PrimaryButton(title: owned ? (equipped ? "Keep wearing" : "Wear this piece") : "Keep following my path") {
            if owned {
                if store.equipRunnerReward(item) { dismiss() }
            } else { dismiss() }
        }
    }
}
