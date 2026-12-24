import SwiftUI

struct FirstRunWelcome: View {
    let start: () -> Void
    /// “I already use EleRun” restores an exported backup file.
    let restore: () -> Void
    let close: () -> Void
    @Environment(SubscriptionStore.self) private var subscription
    @AppStorage("firstRunSampleChosen-v1") private var sampleChosen = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @ScaledMetric(relativeTo: .headline) private var markHeight = 28
    @State private var entered = false
    @State private var time = ClimbTime.at()
    private var instant: Bool { reduceMotion || voiceOver }
    var body: some View {
        ClimbPage(scene: ClimbScene(time: time), label: nil, headingAtTop: true, sceneOpacity: entered || instant ? 1 : 0) {
            HStack(spacing: 9) {
                SprintMark(height: min(markHeight, 36))
                Text("EleRun").font(.headline.weight(.bold))
                Spacer(minLength: 0)
            }.padding(.horizontal, Space.x24)
                .welcomeEntrance(entered || instant, delay: 0.2, instant: instant)
        } summit: { } panel: {
            VStack(alignment: .leading, spacing: Space.x24) {
                VStack(alignment: .leading, spacing: Space.x8) {
                    Text("Find your cardio age.").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                    Text("Two minutes of questions. Then a plan built around it, one easy session at a time.")
                        .font(.body).lineSpacing(2).foregroundStyle(RunStyle.climbText)
                }.fixedSize(horizontal: false, vertical: true)
                VStack(spacing: 10) {
                    Button("Get started", action: start).buttonStyle(ClimbButtonStyle())
                    Button("I already use EleRun", action: restore).buttonStyle(ClimbQuietButtonStyle())
                    Button { sampleChosen = true; close() } label: {
                        Text("Look around with sample data").minimumTapTarget()
                    }.font(.subheadline).foregroundStyle(RunStyle.primaryText).buttonStyle(.plain)
                        .frame(maxWidth: .infinity).padding(.top, Space.x8)
                    if !subscription.hasAccess { price }
                }
            }.padding(.horizontal, Space.x12).padding(.bottom, Space.x4)
                .background { fade }
                .welcomeEntrance(entered || instant, delay: 0.7, instant: instant)
        }
        .animation(instant ? nil : .easeOut(duration: 0.55).delay(0.45), value: entered)
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { entered = true }
        .task { await subscription.loadOffer() }
    }
    /// Before the first question, so the paywall after the last one is no surprise.
    private var price: some View {
        Text(subscription.offer?.summary ?? "EleRun is a monthly subscription.")
            .font(.footnote).foregroundStyle(RunStyle.climbText).multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity)
            .accessibilityIdentifier("welcome.price")
    }
    /// Keeps the words readable over the trail, under every sky.
    private var fade: some View {
        LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black.opacity(0.72), location: 0.2),
                               .init(color: .black.opacity(0.9), location: 0.4), .init(color: .black.opacity(0.96), location: 1)],
                       startPoint: .top, endPoint: .bottom)
            // Out past both edges, also where the system keeps a strip of the screen (iPhone Duo).
            .padding(.top, -96).padding(.horizontal, -600).padding(.bottom, -120)
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}

private extension View {
    func welcomeEntrance(_ visible: Bool, delay: Double, instant: Bool) -> some View {
        opacity(visible ? 1 : 0).offset(y: visible || instant ? 0 : 12)
            .animation(instant ? nil : .easeOut(duration: 0.55).delay(delay), value: visible)
    }
}
