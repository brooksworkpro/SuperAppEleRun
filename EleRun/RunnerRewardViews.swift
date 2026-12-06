import SwiftUI

struct RunnerItemArt: View {
    let item: RunnerReward
    var body: some View {
        ZStack {
            Circle().fill(item.slot == .finish ? item.color : item.color.opacity(RunOpacity.artworkTint))
                .overlay(Circle().strokeBorder(Color.primary.opacity(RunOpacity.artworkBorder), lineWidth: 1))
            if item.slot != .finish {
                Image(systemName: item.design == 0 && item.slot != .shoes ? "circle.slash" : item.slot.symbol)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(item.palette == "Graphite" || item.palette == "Obsidian" ? Color.secondary : item.color)
            }
        }.accessibilityHidden(true)
    }
}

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
        Button(action: action) {
            VStack(spacing: 10) {
                ZStack {
                    RunnerItemArt(item: item).frame(width: 52, height: 52).opacity(owned ? 1 : RunOpacity.lockedArtwork)
                    if !owned {
                        Image(systemName: "lock.fill").font(.caption2.weight(.semibold)).foregroundStyle(.primary)
                            .padding(7).background(RunStyle.raised(scheme), in: Circle())
                            .overlay(Circle().strokeBorder(RunStyle.hairline(scheme), lineWidth: 1))
                            .offset(x: 20, y: 18)
                    }
                }.accessibilityHidden(true)
                Text(item.name).font(.caption.weight(.semibold)).foregroundStyle(.primary)
                    .multilineTextAlignment(.center).frame(minHeight: 28)
                Text(equipped ? "Wearing" : owned ? "Ready" : unlockLabel)
                    .font(RunType.caption).foregroundStyle(RunStyle.secondaryText)
                    .multilineTextAlignment(.center).frame(minHeight: 24)
            }.padding(.horizontal, 12).padding(.vertical, 16).frame(maxWidth: .infinity)
                .background(owned ? RunStyle.surface : RunStyle.elevated, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(equipped ? RunStyle.primaryText : RunStyle.hairline(scheme), lineWidth: equipped ? 2 : 1))
                .overlay(alignment: .topTrailing) {
                    if equipped { Image(systemName: "checkmark.circle.fill").foregroundStyle(RunStyle.primaryText).padding(Space.x8) }
                }
        }.buttonStyle(.feedbackPlain)
            .accessibilityLabel("\(item.name), \(equipped ? "wearing" : owned ? "ready" : "locked"). \(owned ? "Choose this piece" : "Preview and view requirements")")
            .accessibilityAddTraits(equipped ? .isSelected : [])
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
