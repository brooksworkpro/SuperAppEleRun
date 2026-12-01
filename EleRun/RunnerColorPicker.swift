import SwiftUI
import UIKit

struct RunnerCustomColorView: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let target: RunnerSlot
    @State private var color = Color.orange
    @State private var prepared = false

    private var hex: UInt32 {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &a)
        return UInt32((r * 255).rounded()) << 16 | UInt32((g * 255).rounded()) << 8 | UInt32((b * 255).rounded())
    }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    RunnerStage(colors: [target.rawValue: hex]).frame(height: 250)
                    ColorPicker("Choose any solid color", selection: $color, supportsOpacity: false)
                        .accessibilityIdentifier("runner.customColorWheel")
                    Text("Preview only until you tap Use color. Changes the \(target.colorTitle.lowercased()), not your other gear.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Button("Use color") {
                    var vault = store.runnerVault
                    if vault.gearColors == nil { vault.gearColors = [:] }
                    vault.gearColors?[target.rawValue] = hex
                    if store.saveRunnerVault(vault) { dismiss() }
                }.font(.headline)
            }
            .navigationTitle("Custom color").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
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
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(spacing: 10) {
                Circle().fill(AngularGradient(colors: [.red, .yellow, .green, .cyan, .blue, .purple, .red], center: .center))
                    .frame(width: 46, height: 46).overlay(Image(systemName: "plus").foregroundStyle(.white).bold())
                Text("Custom").font(.caption.weight(.semibold)).frame(minHeight: 28)
                Text("Color wheel").font(.caption2).foregroundStyle(.secondary).frame(minHeight: 24)
            }.padding(.vertical, 14).frame(maxWidth: .infinity)
                .background(.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 18))
        }.buttonStyle(.plain).accessibilityLabel("Custom color, open color wheel")
    }
}
