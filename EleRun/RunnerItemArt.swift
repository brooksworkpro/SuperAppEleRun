import SwiftUI

/// The same paths and palette resolution as the full runner, never a second icon catalog.
struct RunnerItemArt: View {
    let item: RunnerReward
    var vault: RunnerVault = RunnerVault()
    var body: some View {
        Group {
            if item.slot == .finish { Circle().fill(item.color).frame(width: 40, height: 40) }
            else if item.design == 0 && item.slot != .shoes {
                Image(systemName: "circle.slash").font(.system(size: 28, weight: .light)).foregroundStyle(RunStyle.tertiaryText)
            } else { drawing }
        }.accessibilityHidden(true)
    }
    private var loadout: RunnerVault {
        var next = vault
        if let step = RunnerUnlockPath.step(item.id) { for earlier in RunnerUnlockPath.all.prefix(step.number) { next.record(earlier) } }
        if !next.earned.contains(item.id) { next.earned.append(item.id) }
        next.equipped[item.slot.rawValue] = item.id
        if vault.selection(item.slot).id != item.id { next.gearColors?[item.slot.rawValue] = nil }
        return next
    }
    private var drawing: some View {
        let next = loadout
        return Canvas { context, size in
            let scale = min(size.width / 64, size.height / 40)
            context.translateBy(x: (size.width - 64 * scale) / 2, y: (size.height - 40 * scale) / 2)
            context.scaleBy(x: scale, y: scale)
            if item.slot == .shoes {
                context.translateBy(x: 24, y: 23); context.scaleBy(x: 1.8, y: 1.8)
                RunnerFigureDetails.shoe(&context, ankle: .zero, angle: 0, female: false, vault: next, far: false)
            } else if item.slot == .headwear || item.slot == .eyewear {
                context.translateBy(x: -76, y: -20)
                RunnerFigureDetails.head(&context, female: vault.body == .female, ponytail: 0, color: Color(hex: Contrast.mix(next.colorHex(.finish), toward: 0xFFFFFF, amount: 0.08)))
                if item.slot == .headwear {
                    RunnerEquipment.headwear(&context, head: CGPoint(x: 111, y: 46), radius: 14, item: item, color: next.color(.headwear))
                } else {
                    RunnerEquipment.face(&context, head: CGPoint(x: 111, y: 46), radius: 14, item: item, color: next.color(.eyewear), ink: .white.opacity(0.65))
                }
            } else if item.slot == .effect {
                context.translateBy(x: -18, y: -43); context.scaleBy(x: 0.5, y: 0.5)
                RunnerTrails.draw(&context, size: 200, item: item, color: next.color(.effect), phase: 0)
            }
        }
    }
}
