import SwiftUI

struct RunnerItemArt: View {
    let item: RunnerReward
    var body: some View {
        ZStack {
            if item.slot == .finish {
                Circle().fill(LinearGradient(colors: [.white.opacity(0.8), item.color, item.color.opacity(0.45), item.color],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay(Circle().strokeBorder(.white.opacity(0.35), lineWidth: 1))
                    .padding(14)
            } else {
                GearSilhouette(slot: item.slot, design: item.design)
                    .fill(LinearGradient(colors: [Color(white: 0.82), Color(white: 0.35), Color(white: 0.64)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay {
                        GearSilhouette(slot: item.slot, design: item.design).stroke(.white.opacity(0.3), lineWidth: 0.7)
                    }.padding(12)
                Capsule().fill(item.color).frame(width: 27, height: 3).offset(y: 9)
            }
        }
        .shadow(color: .black.opacity(0.18), radius: 8, y: 6)
        .accessibilityHidden(true)
    }
}

private struct GearSilhouette: Shape {
    let slot: RunnerSlot
    let design: Int
    func path(in rect: CGRect) -> Path {
        var path = Path()
        func p(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: rect.minX + rect.width * x, y: rect.minY + rect.height * y) }
        func polygon(_ points: [(Double, Double)]) {
            path.move(to: p(points[0].0, points[0].1))
            for point in points.dropFirst() { path.addLine(to: p(point.0, point.1)) }
            path.closeSubpath()
        }
        switch slot {
        case .suit:
            let sleeve = design == 2 || design == 3 ? 0.59 : 0.35
            polygon([(0.32, 0.15), (0.42, 0.2), (0.58, 0.2), (0.68, 0.15), (0.94, sleeve),
                     (0.78, sleeve + 0.09), (0.7, 0.38), (0.71, 0.88), (0.29, 0.88), (0.3, 0.38),
                     (0.22, sleeve + 0.09), (0.06, sleeve)])
        case .shoes:
            path.move(to: p(0.15, 0.35))
            path.addQuadCurve(to: p(0.5, 0.50), control: p(0.32, 0.55))
            path.addQuadCurve(to: p(0.88, 0.65), control: p(0.80, 0.46))
            path.addLine(to: p(0.91, 0.78))
            path.addQuadCurve(to: p(0.11, 0.77), control: p(0.5, design >= 3 ? 0.94 : 0.86))
            path.addLine(to: p(0.09, 0.53)); path.closeSubpath()
        case .headwear:
            if design == 3 || design == 4 {
                path.addEllipse(in: CGRect(x: rect.width * 0.21, y: rect.height * 0.2, width: rect.width * 0.58, height: rect.height * 0.5))
            }
            path.addRoundedRect(in: CGRect(x: rect.width * 0.13, y: rect.height * 0.51, width: rect.width * 0.74, height: rect.height * 0.16), cornerSize: CGSize(width: 8, height: 8))
            if design == 2 || design == 3 { polygon([(0.4, 0.64), (0.88, 0.62), (0.97, 0.75), (0.6, 0.73)]) }
        case .eyewear:
            polygon([(0.08, 0.37), (0.45, 0.42), (0.55, 0.42), (0.92, 0.37), (0.85, 0.68),
                     (0.59, 0.68), (0.5, 0.53), (0.41, 0.68), (0.15, 0.68)])
        case .accessory:
            if design == 5 || design == 6 {
                polygon([(0.21, 0.18), (0.40, 0.23), (0.42, 0.7), (0.58, 0.7), (0.60, 0.23), (0.79, 0.18), (0.88, 0.83), (0.12, 0.83)])
            } else {
                path.addRoundedRect(in: CGRect(x: rect.width * 0.38, y: rect.height * 0.08, width: rect.width * 0.24, height: rect.height * 0.84), cornerSize: CGSize(width: 6, height: 6))
                path.addRoundedRect(in: CGRect(x: rect.width * 0.25, y: rect.height * 0.32, width: rect.width * 0.5, height: rect.height * 0.4), cornerSize: CGSize(width: 10, height: 10))
            }
        case .effect:
            for i in 0..<3 {
                let y = 0.25 + Double(i) * 0.22
                polygon([(0.12 + Double(i) * 0.09, y), (0.91, y - 0.10), (0.77, y + 0.07), (0.10, y + 0.04)])
            }
        case .finish: path.addEllipse(in: rect)
        }
        return path
    }
}

struct RunnerRewardCard: View {
    let item: RunnerReward
    let vault: RunnerVault
    let activity: RunnerActivity
    let action: () -> Void
    private var owned: Bool { vault.owns(item) }
    private var equipped: Bool { vault.selection(item.slot).id == item.id }
    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(item.tier.numeral).tracking(2)
                    Spacer()
                    Image(systemName: equipped ? "checkmark" : owned ? "lock.open" : "lock")
                }.font(.caption2).foregroundStyle(item.tier.color)
                RunnerItemArt(item: item).frame(height: 92).frame(maxWidth: .infinity)
                Text(item.name).font(.subheadline.weight(.medium)).foregroundStyle(.primary)
                    .frame(minHeight: 40, alignment: .bottom).multilineTextAlignment(.leading)
                Text(equipped ? "Equipped" : owned ? (item.starter ? "Starter edition" : "In your collection") : item.requirements.first?.label ?? "")
                    .font(.caption2).foregroundStyle(equipped ? RunStyle.orange : .secondary).lineLimit(2)
                    .frame(minHeight: 28, alignment: .top)
                SwiftUI.ProgressView(value: owned ? 1 : activity.progress(item))
                    .tint(owned ? item.tier.color.opacity(0.65) : RunStyle.orange)
            }.padding(16).background(.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 20))
                .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(equipped ? RunStyle.orange.opacity(0.5) : .primary.opacity(0.07), lineWidth: 0.7))
        }.buttonStyle(.plain)
            .accessibilityLabel("\(item.name), \(item.tier.title), \(equipped ? "equipped" : owned ? "owned" : "locked"). Preview and view requirements.")
    }
}

struct RunnerProgressRows: View {
    let item: RunnerReward
    let activity: RunnerActivity
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            ForEach(item.requirements, id: \.metric) { requirement in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(requirement.label).font(.subheadline)
                        Spacer()
                        Text("\(min(activity[requirement.metric], requirement.target)) / \(requirement.target)")
                            .font(.caption).monospacedDigit().foregroundStyle(.secondary)
                    }
                    SwiftUI.ProgressView(value: Double(min(activity[requirement.metric], requirement.target)), total: Double(requirement.target))
                        .tint(item.tier.color)
                }
            }
        }
    }
}
