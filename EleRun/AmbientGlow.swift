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

// Temporary non-saving visual review, removed before the final build.
struct ProgressReview: View {
    @State private var index = 0
    private let names = ["Sample Progress", "Fresh Progress", "1 · Goal zone", "2 · First measured", "3 · Different test", "4 · Lower", "5 · Steady", "6 · Higher"]
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button("Previous") { index = max(0, index - 1) }.accessibilityIdentifier("progressReview.previous")
                Spacer()
                Text(names[index]).font(.caption)
                Spacer()
                Button("Next") { index = min(7, index + 1) }.accessibilityIdentifier("progressReview.next")
            }.padding(8).background(.black)
            ProgressReviewCase(index: index).id(index)
        }
    }
}
private struct ProgressReviewCase: View {
    @State private var store: EleRunStore
    let index: Int
    init(index: Int) { self.index = index; _store = State(initialValue: EleRunStore(progressReview: index)) }
    var body: some View {
        Group {
            if index < 2 { HealthView() }
            else {
                NavigationStack {
                    CardioAgeReveal(result: store.fitnessResults.last!, previousAge: nil, previousWasProfile: index == 3, referenceSex: .female)
                }
            }
        }.environment(store)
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
