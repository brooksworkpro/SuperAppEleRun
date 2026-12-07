import SwiftUI

struct RunnerRewardCard: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    let item: RunnerReward
    let vault: RunnerVault
    let activity: RunnerActivity
    let action: () -> Void
    private var owned: Bool { vault.owns(item) }
    private var equipped: Bool {
        vault.selection(item.slot).id == item.id && (item.slot != .finish || vault.gearColors?[item.slot.rawValue] == nil)
    }

    var body: some View {
        RunnerCollectionTile(title: item.name, owned: owned, selected: equipped,
            caption: RunnerUnlockPath.shortCaption(item.id), action: action) {
            RunnerItemArt(item: item, vault: vault)
        }
    }
    private var unlockLabel: String { RunnerUnlockPath.caption(item.id) }
}

struct RunnerProgressRows: View {
    @Environment(EleRunStore.self) private var store
    let item: RunnerReward
    let activity: RunnerActivity
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            ForEach(item.unlockRequirements, id: \.metric) { requirement in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(requirement.label(units: store.preferences.units)).font(.subheadline)
                        Spacer()
                        Text(progressText(requirement))
                            .font(.caption).monospacedDigit().foregroundStyle(.secondary)
                    }
                    SwiftUI.ProgressView(value: progressValue(requirement), total: Double(requirement.target))
                        .tint(RunStyle.primaryText)
                }
            }
        }
    }
    private func progressValue(_ requirement: RunnerRequirement) -> Double {
        min(requirement.metric == .distance ? activity.distanceKM : Double(activity[requirement.metric]), Double(requirement.target))
    }
    private func progressText(_ requirement: RunnerRequirement) -> String {
        if requirement.metric == .distance {
            let units = store.preferences.units
            return "\(units.milestoneDistance(progressValue(requirement))) / \(units.milestoneDistance(Double(requirement.target)))"
        }
        return "\(min(activity[requirement.metric], requirement.target)) / \(requirement.target)"
    }
}
