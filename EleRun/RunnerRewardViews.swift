import SwiftUI

struct RunnerItemArt: View {
    let item: RunnerReward
    var body: some View {
        ZStack {
            Circle().fill(item.slot == .finish ? item.color : item.color.opacity(0.16))
                .overlay(Circle().strokeBorder(Color.primary.opacity(0.25), lineWidth: 1))
            if item.slot != .finish {
                Image(systemName: item.design == 0 && item.slot != .shoes ? "circle.slash" : item.slot.symbol)
                    .font(.system(size: 22, weight: .semibold))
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
                    RunnerItemArt(item: item).frame(width: 46, height: 46)
                    if !owned {
                        Circle().fill(.black.opacity(0.5)).frame(width: 46, height: 46)
                        Image(systemName: "lock.fill").font(.caption.bold()).foregroundStyle(.white)
                    }
                }.accessibilityHidden(true)
                Text(item.name).font(.caption.weight(.semibold)).foregroundStyle(owned ? .primary : .secondary)
                    .multilineTextAlignment(.center).frame(minHeight: 28)
                Text(equipped ? "Wearing" : owned ? "Ready" : unlockLabel)
                    .font(.caption2).foregroundStyle(equipped ? RunStyle.orange : .secondary)
                    .multilineTextAlignment(.center).frame(minHeight: 24)
            }.padding(.horizontal, 5).padding(.vertical, 14).frame(maxWidth: .infinity)
                .background(RunStyle.card(scheme), in: RoundedRectangle(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(equipped ? RunStyle.orange : RunStyle.hairline(scheme), lineWidth: equipped ? 2 : 1))
                .overlay(alignment: .topTrailing) {
                    if equipped { Image(systemName: "checkmark.circle.fill").foregroundStyle(RunStyle.orange).padding(7) }
                }
        }.buttonStyle(.plain)
            .accessibilityLabel("\(item.name), \(equipped ? "wearing" : owned ? "ready" : "locked"). \(owned ? "Choose this piece" : "Preview and view requirements")")
            .accessibilityAddTraits(equipped ? .isSelected : [])
    }
    private var unlockLabel: String {
        guard let requirement = item.requirements.first else { return "Ready" }
        switch requirement.metric {
        case .workouts: return "\(requirement.target) workouts"
        case .distance: return store.preferences.units.milestoneDistance(Double(requirement.target))
        case .weeks: return "\(requirement.target) active weeks"
        case .months: return "\(requirement.target) active months"
        case .streak: return "\(requirement.target) two-day weeks"
        default: return requirement.label(units: store.preferences.units)
        }
    }
}

struct RunnerProgressRows: View {
    @Environment(EleRunStore.self) private var store
    let item: RunnerReward
    let activity: RunnerActivity
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            ForEach(item.requirements, id: \.metric) { requirement in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(requirement.label(units: store.preferences.units)).font(.subheadline)
                        Spacer()
                        Text(progressText(requirement))
                            .font(.caption).monospacedDigit().foregroundStyle(.secondary)
                    }
                    SwiftUI.ProgressView(value: progressValue(requirement), total: Double(requirement.target))
                        .tint(RunStyle.orange)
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
