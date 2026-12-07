import SwiftUI

struct FirstRunHeart: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var visible = false
    @Bindable var draft: FirstRunDraft
    let back: () -> Void
    let next: () -> Void
    @State private var invalid: Set<String> = []
    @State private var timer = false
    private var pulse: Binding<Double> {
        Binding(get: { Double(draft.profile.restingHR) }, set: { draft.profile.restingHR = Int($0) })
    }
    var body: some View {
        FirstRunPage {
            VStack(alignment: .leading, spacing: 24) {
                FirstRunTopBar(step: 3, back: back)
                FirstRunHeading(title: "Resting heart rate", subtitle: "Sit quietly for a minute. Count your pulse for 30 seconds, then double it.")
                heart.frame(maxWidth: .infinity)
                MeasurementStepper(title: "Resting heart rate", value: pulse, range: 35...130, step: 1, input: .pulse, pulseHero: true)
                Button("Count with a 30-second timer") { timer = true }
                    .buttonStyle(SecondaryButtonStyle())
                health
                Text("Most adults rest between 60 and 100 bpm. Lower usually means fitter.")
                    .font(.footnote).foregroundStyle(RunStyle.secondaryText)
            }
        } actions: {
            PrimaryButton(title: "Continue", action: next).disabled(!invalid.isEmpty || draft.readingHealth)
        }
        .onPreferenceChange(InvalidMeasurementsKey.self) { invalid = $0 }
        .sheet(isPresented: $timer) {
            FirstRunPulseTimer { bpm in draft.profile.restingHR = bpm }
        }
    }
    private var heart: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion || !visible || scenePhase != .active)) { context in
            let period = 60 / Double(max(35, draft.profile.restingHR))
            let phase = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: period) / period
            let beat = reduceMotion ? 0 : max(0, sin(phase * .pi * 2))
            ZStack {
                Circle().fill(RadialGradient(colors: [RunStyle.orange.opacity(0.22 + beat * 0.16), .clear],
                                             center: .center, startRadius: 0, endRadius: 64))
                    .frame(width: 128, height: 128).scaleEffect(1 + beat * 0.12)
                Image(systemName: "heart.fill").font(.system(size: 64))
                    .foregroundStyle(LinearGradient(colors: [RunStyle.orange, RunStyle.accentText], startPoint: .top, endPoint: .bottom))
                    .scaleEffect(1 + beat * 0.08)
            }
        }.frame(height: 128).accessibilityHidden(true)
            .onAppear { visible = true }.onDisappear { visible = false }
    }
    @ViewBuilder private var health: some View {
        if store.health.isAvailable {
            FirstRunHealthButton(title: "Use Apple Health", busy: draft.readingHealth) {
                Task { await draft.fillHealth([.restingHR], store: store) }
            }
            if let message = draft.heartHealthMessage { Text(message).font(.footnote).foregroundStyle(RunStyle.secondaryText) }
        }
    }
}
