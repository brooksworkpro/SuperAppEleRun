import SwiftUI

struct AppColorway: Identifiable {
    let name: String
    let hex: UInt32
    let deep: UInt32
    let level: Int
    var id: String { name }
    var color: Color { Color(hex: hex) }
    static let all: [AppColorway] = [
        .init(name: "Ember", hex: 0xFF6B2C, deep: 0xB63F12, level: 1),
        .init(name: "Sunrise", hex: 0xF5A623, deep: 0xD9820A, level: 3),
        .init(name: "Ocean", hex: 0x1FA2FF, deep: 0x0A78D1, level: 6),
        .init(name: "Forest", hex: 0x22B573, deep: 0x13874F, level: 10),
        .init(name: "Midnight Gold", hex: 0xD9A441, deep: 0xA87A22, level: 12),
        .init(name: "Rose", hex: 0xF0457A, deep: 0xC4245A, level: 15),
        .init(name: "Twilight", hex: 0x8B5CF6, deep: 0x6435D6, level: 20)
    ]
}

struct RunnerPose: Identifiable {
    let id: String
    let name: String
    let symbol: String
    let level: Int
    var requires5K = false
    func label(units: RunUnits) -> String {
        RunnerUnlockPath.caption(id)
    }
    static let all: [RunnerPose] = [
        .init(id: "stride", name: "Stride", symbol: "figure.run", level: 1),
        .init(id: "jog", name: "Easy jog", symbol: "figure.walk", level: 2),
        .init(id: "sprint", name: "Sprint", symbol: "hare.fill", level: 5),
        .init(id: "victory", name: "Victory", symbol: "figure.arms.open", level: 1, requires5K: true),
        .init(id: "wave", name: "Wave", symbol: "hand.wave.fill", level: 11)
    ]
}

extension RunnerVault {
    var currentPose: String {
        guard let pose = RunnerPose.all.first(where: { $0.id == poseID }), owns(pose) else { return "stride" }
        return pose.id
    }
    func owns(_ pose: RunnerPose) -> Bool { pose.id == "stride" || hasUnlocked(pose.id) }
    func owns(_ theme: AppColorway) -> Bool { theme.id == "Ember" || hasUnlocked(theme.id) }
}

struct AppearanceOptionTile: View {
    @Environment(\.colorScheme) private var scheme
    let title: String
    let symbol: String?
    let color: Color
    let owned: Bool
    let selected: Bool
    let caption: String
    var selectedText = "Wearing"
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 10) {
                ZStack {
                    Circle().fill(symbol == nil ? color : color.opacity(RunOpacity.artworkTint)).frame(width: 46, height: 46)
                        .opacity(owned ? 1 : RunOpacity.lockedArtwork)
                    if let symbol {
                        Image(systemName: symbol).font(RunType.headline).foregroundStyle(color)
                            .opacity(owned ? 1 : RunOpacity.lockedArtwork)
                    }
                    if !owned {
                        Image(systemName: "lock.fill").font(.caption2.weight(.semibold)).foregroundStyle(.primary)
                            .padding(7).background(RunStyle.raised(scheme), in: Circle())
                            .overlay(Circle().strokeBorder(RunStyle.hairline(scheme), lineWidth: 1))
                            .offset(x: 20, y: 16)
                    }
                }.accessibilityHidden(true)
                Text(title).font(.caption.weight(.semibold)).foregroundStyle(.primary)
                    .multilineTextAlignment(.center).frame(minHeight: 28)
                Text(selected ? selectedText : owned ? "Ready" : caption)
                    .font(RunType.caption).foregroundStyle(RunStyle.secondaryText)
                    .multilineTextAlignment(.center).frame(minHeight: 24)
            }
            .padding(.horizontal, 12).padding(.vertical, 16).frame(maxWidth: .infinity)
            .background(owned ? RunStyle.surface : RunStyle.elevated, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(selected ? RunStyle.primaryText : RunStyle.hairline(scheme), lineWidth: selected ? 2 : 1))
            .overlay(alignment: .topTrailing) {
                if selected { Image(systemName: "checkmark.circle.fill").foregroundStyle(RunStyle.primaryText).padding(Space.x8) }
            }
        }.buttonStyle(.feedbackPlain)
            .accessibilityLabel("\(title), \(selected ? "wearing" : owned ? "ready" : caption)")
            .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
