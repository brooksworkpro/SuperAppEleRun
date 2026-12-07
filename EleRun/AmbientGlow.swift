import SwiftUI

/// Scroll-content decoration only: fixed radial gradients, no blur or running animation.
struct AmbientGlow: View {
    var body: some View {
        GeometryReader { geometry in
            if RunStyle.isSignature {
                radial(RunStyle.orange, opacity: 0.30, diameter: 400)
                    .position(x: geometry.size.width * 0.88, y: 110)
                radial(RunStyle.goal, opacity: 0.24, diameter: 360)
                    .position(x: geometry.size.width * 0.05, y: 290)
            } else {
                radial(RunStyle.orange, opacity: 0.40, diameter: 560)
                    .position(x: geometry.size.width * 0.65, y: 150)
            }
        }
        .frame(height: 520).allowsHitTesting(false).accessibilityHidden(true)
    }
    private func radial(_ color: Color, opacity: Double, diameter: CGFloat) -> some View {
        Circle().fill(RadialGradient(colors: [color.opacity(opacity), color.opacity(0)],
                                     center: .center, startRadius: 0, endRadius: diameter / 2))
            .frame(width: diameter, height: diameter)
    }
}

// Temporary non-saving visual check; removed before the final build.
struct ColorwayReviewView: View {
    @Environment(EleRunStore.self) private var store
    @State private var index = 7
    private let date = Date.now
    private let names = ["Today", "Warm-up", "Jog", "Walk", "Paused", "Finish questions", "Summary"]
    private var step: Int { index % names.count }
    private var colorway: String { index < names.count ? "Twilight" : "Sunrise" }
    private var record: WorkoutRecord { store.state.workouts.last! }
    private var session: ActiveSession {
        let elapsed: Double = step == 1 ? 100 : step == 3 ? 310 : 255
        return ActiveSession(startedAt: date.addingTimeInterval(-elapsed), kind: .walkRun,
                             accumulated: elapsed, resumedAt: step == 4 ? nil : date,
                             plan: record.training?.plan)
    }
    var body: some View {
        content
            .allowsHitTesting(step == 5)
            .safeAreaInset(edge: .bottom, spacing: 0) { reviewControls }
            .onChange(of: colorway, initial: true) { _, name in BrandPalette.shared.name = name }
    }
    @ViewBuilder private var content: some View {
        switch step {
        case 0: HomeView()
        case 1...4:
            NavigationStack {
                ActiveWorkoutPanel(session: session, date: date)
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        WorkoutSessionControls(session: session, date: date, finish: {}, options: {})
                            .padding(.horizontal, 20).padding(.top, 20).padding(.bottom, 12)
                            .background { CanvasBarBackground() }
                    }
                    .toolbar { ToolbarItem(placement: .principal) { WorkoutLiveTitle(session: session, date: date) } }
            }.emberScreen()
        case 5: WorkoutFinishFlow(record: record, units: store.preferences.units, goAgain: { _ in }).id(colorway)
        default: NavigationStack { WorkoutSummaryView(workoutID: record.id) }.emberScreen().id(colorway)
        }
    }
    private var reviewControls: some View {
        HStack {
            Button("Previous") { index = max(0, index - 1) }.accessibilityIdentifier("review.previous")
            Spacer()
            Text("\(colorway) · \(names[step])").font(.caption)
            Spacer()
            Button("Next") { index = (index + 1) % 14 }.accessibilityIdentifier("review.next")
        }.padding(12).background(.black).foregroundStyle(.white)
    }
}

struct WorkoutPhaseGlow: View {
    let kind: PhaseKind
    let paused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        ZStack {
            glow(.warmUp).opacity(kind == .warmUp || kind == .coolDown ? 1 : 0)
            glow(.jog).opacity(kind == .jog ? 1 : 0)
            glow(.walk).opacity(kind == .walk ? 1 : 0)
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.6), value: kind)
        .opacity(paused ? 0.30 : 1)
        .allowsHitTesting(false).accessibilityHidden(true)
    }
    private func glow(_ phase: PhaseKind) -> some View {
        RadialGradient(colors: [RunStyle.phaseGlow(phase).opacity(RunStyle.phaseGlowOpacity(phase)), .clear],
                       center: .center, startRadius: 0, endRadius: 200)
            .frame(width: 400, height: 400)
    }
}
