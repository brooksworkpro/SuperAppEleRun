import SwiftUI

struct FirstRunWelcome: View {
    let start: () -> Void
    /// “I already use EleRun” restores an exported backup file.
    let restore: () -> Void
    let close: () -> Void
    @AppStorage("firstRunSampleChosen-v1") private var sampleChosen = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @ScaledMetric(relativeTo: .headline) private var markHeight = 28
    @State private var entered = false
    private var instant: Bool { reduceMotion || voiceOver }
    var body: some View {
        FirstRunPage {
            VStack(alignment: .leading, spacing: 24) {
                HStack(spacing: 9) {
                    SprintMark(height: markHeight)
                    Text("EleRun").font(.headline.bold())
                }.welcomeEntrance(entered || instant, delay: 0.2, instant: instant)
                FirstRunTeaser().padding(.vertical, 12)
                    .welcomeEntrance(entered || instant, delay: 0.45, instant: instant)
                FirstRunHeading(title: "Find your cardio age.", subtitle: "Two minutes of questions. Then a plan that brings it down, one easy session at a time.")
                    .welcomeEntrance(entered || instant, delay: 0.7, instant: instant)
            }
        } actions: {
            VStack(spacing: 10) {
                PrimaryButton(title: "Get started", action: start)
                Button("I already use EleRun", action: restore).buttonStyle(SecondaryButtonStyle())
                Button("Look around with sample data") { sampleChosen = true; close() }
                    .font(.footnote).foregroundStyle(RunStyle.secondaryText).frame(minHeight: 44)
                    .buttonStyle(.plain)
            }.welcomeEntrance(entered || instant, delay: 0.7, instant: instant)
        }.onAppear { entered = true }
    }
}

private extension View {
    func welcomeEntrance(_ visible: Bool, delay: Double, instant: Bool) -> some View {
        opacity(visible ? 1 : 0).offset(y: visible || instant ? 0 : 12)
            .animation(instant ? nil : .easeOut(duration: 0.55).delay(delay), value: visible)
    }
}
