import SwiftUI

extension EleRunStore {
    var runnerBody: RunnerBody { runnerVault.body ?? RunnerBody.following(profile.referenceSex) }
    @discardableResult func setRunnerBody(_ body: RunnerBody) -> Bool {
        var next = runnerVault; next.body = body
        return saveRunnerVault(next)
    }
}

struct RunnerBodySwitch: View {
    @Environment(EleRunStore.self) private var store
    var body: some View {
        Picker("Runner body", selection: Binding(get: { store.runnerBody }, set: { _ = store.setRunnerBody($0) })) {
            ForEach(RunnerBody.allCases) { Text($0.title).tag($0) }
        }.pickerStyle(.segmented).frame(width: 180).minimumTapTarget().frame(maxWidth: .infinity)
    }
}

struct RunnerBodyChooser: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var selection: RunnerBody?
    @State private var paused = false
    private var chosen: RunnerBody { selection ?? store.runnerBody }
    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                Text("Choose your runner").font(.largeTitle.bold()).frame(maxWidth: .infinity, alignment: .leading)
                Text("Pick the runner that feels like you. You can switch anytime.")
                    .foregroundStyle(RunStyle.secondaryText).frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 12) { ForEach(RunnerBody.allCases) { card($0) } }
                Button { paused.toggle() } label: {
                    Label(paused ? "Play animation" : "Pause animation", systemImage: paused ? "play.fill" : "pause.fill")
                        .font(.footnote.weight(.semibold)).padding(.horizontal, 16).frame(minHeight: 44)
                        .background(RunStyle.elevated, in: Capsule())
                }.buttonStyle(.feedbackPlain)
                Text("Gear, colors and theme carry over. With Reduce Motion on, your runner holds a still pose.")
                    .font(.footnote).foregroundStyle(RunStyle.secondaryText)
            }.padding(20)
        }.emberScreen().navigationTitle("").navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
            .safeAreaInset(edge: .bottom) {
                Button("Use \(chosen.rawValue) runner") {
                    if store.setRunnerBody(chosen) { dismiss() }
                }.buttonStyle(PrimaryButtonStyle()).padding(20).background(.black)
            }
            .onAppear {
                if selection == nil { selection = store.runnerBody }
                if store.runnerVault.body == nil { _ = store.setRunnerBody(chosen) }
            }
    }
    private func card(_ body: RunnerBody) -> some View {
        Button { selection = body } label: {
            VStack(spacing: 10) {
                RunnerStage(bodyChoice: body, looping: true, playbackPaused: paused, interactive: false)
                    .frame(height: 200).background(RunnerStageGlow())
                HStack {
                    Text(body.title).font(.headline)
                    if chosen == body { Image(systemName: "checkmark.circle.fill").foregroundStyle(RunStyle.accentText) }
                }
            }.padding(.vertical, 16).frame(maxWidth: .infinity)
                .background(RunStyle.surface, in: RoundedRectangle(cornerRadius: 24))
                .overlay { if chosen == body { RoundedRectangle(cornerRadius: 24).fill(LinearGradient(colors: [RunStyle.orange.opacity(0.14), .clear], startPoint: .top, endPoint: .center)) } }
                .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(chosen == body ? RunStyle.accentText : RunStyle.border, lineWidth: chosen == body ? 1.5 : 1))
        }.buttonStyle(.feedbackPlain).foregroundStyle(RunStyle.primaryText)
            .accessibilityLabel("\(body.title) runner").accessibilityAddTraits(chosen == body ? .isSelected : [])
    }
}

struct RunnerStageGlow: View {
    var body: some View {
        RadialGradient(stops: [.init(color: RunStyle.orange.opacity(0.26), location: 0), .init(color: RunStyle.goal.opacity(0.08), location: 0.5), .init(color: .clear, location: 1)], center: .center, startRadius: 0, endRadius: 170)
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}
