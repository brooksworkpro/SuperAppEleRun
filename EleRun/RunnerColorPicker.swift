import SwiftUI
import UIKit

struct RunnerCustomColorView: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let target: RunnerSlot
    @State private var color = Color.orange
    @State private var prepared = false

    @ViewBuilder private var unlockedContents: some View {
        Section {
            RunnerStage(colors: [target.rawValue: hex]).frame(height: 250)
            ColorPicker("Choose any solid color", selection: $color, supportsOpacity: false)
                .accessibilityIdentifier("runner.customColorWheel")
            Text("Changes only the \(target.colorTitle.lowercased()). Preview until you tap Use color.")
                .font(.caption).foregroundStyle(.secondary)
        }
        Button("Use color") {
            guard store.runnerVault.ownsColorWheel else { return }
            var vault = store.runnerVault
            if vault.gearColors == nil { vault.gearColors = [:] }
            vault.gearColors?[target.rawValue] = hex
            if store.saveRunnerVault(vault) { dismiss() }
        }.buttonStyle(PrimaryButtonStyle())
    }
    private var hex: UInt32 {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &a)
        return UInt32((r * 255).rounded()) << 16 | UInt32((g * 255).rounded()) << 8 | UInt32((b * 255).rounded())
    }
    var body: some View {
        NavigationStack {
            Form {
                if store.runnerVault.ownsColorWheel {
                    unlockedContents
                } else {
                    Section {
                        Label("The final unlock", systemImage: "lock.fill").font(.headline)
                        Text("Custom color wheel unlocks last.")
                        Text(RunnerUnlockPath.caption(RunnerUnlockPath.wheelID)).font(.subheadline)
                        Text("Earned, not purchased.").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }.emberSection()
            .emberList()
            .navigationTitle("Custom color").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { AppBackButton() } }
            .onAppear {
                guard !prepared else { return }
                color = store.runnerVault.color(target); prepared = true
            }
        }
    }
}

extension RunnerSlot {
    var colorTitle: String {
        switch self {
        case .finish: "Runner"
        case .headwear: "Hat & band"
        case .effect: "Trail"
        default: title
        }
    }
    static let colorTargets: [RunnerSlot] = [.finish, .headwear, .eyewear, .shoes, .effect]
}

struct ColorWheelTile: View {
    @Environment(\.colorScheme) private var scheme
    let owned: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(spacing: 10) {
                Circle().fill(AngularGradient(colors: [.red, .yellow, .green, .cyan, .blue, .purple, .red], center: .center))
                    .frame(width: 46, height: 46)
                    .overlay(Image(systemName: owned ? "plus" : "lock.fill").foregroundStyle(.white).bold())
                Text("Custom").font(.caption.weight(.semibold)).frame(minHeight: 28)
                Text(owned ? "Color wheel" : "Final unlock").font(.caption2).foregroundStyle(.secondary).frame(minHeight: 24)
            }.padding(.vertical, 16).frame(maxWidth: .infinity)
                .background(RunStyle.surface, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(RunStyle.hairline(scheme), lineWidth: 1))
        }.buttonStyle(.feedbackPlain).accessibilityLabel(owned ? "Custom color, open color wheel" : "Custom color locked, final unlock. View requirements")
    }
}
