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

// Temporary non-saving visual verification; removed before the final build.
struct ColorReviewPreview: View {
    @Environment(EleRunStore.self) private var store
    @State private var page = "Today"
    @State private var theme = "Ember"
    @State private var now = Date()
    private let pages = ["Today", "Warm-up", "Jog", "Walk", "Paused", "Finish", "Summary"]
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Menu(theme) {
                    Button("Ember") { theme = "Ember" }
                    Button("Ocean") { theme = "Ocean" }
                }.accessibilityIdentifier("review.color")
                Spacer()
                Menu(page) { ForEach(pages, id: \.self) { name in Button(name) { page = name } } }
                    .accessibilityIdentifier("review.screen")
            }.font(.headline).padding(12).background(.black)
            content
        }
        .onChange(of: theme) { _, name in BrandPalette.shared.name = name }
    }
    @ViewBuilder private var content: some View {
        switch page {
        case "Today": HomeView()
        case "Finish":
            if var record = store.state.workouts.first {
                let _ = record.capture = WorkoutCapture(mode: .outdoor, distanceMeters: 1000)
                WorkoutFinishFlow(record: record, units: store.preferences.units, goAgain: { _ in }).allowsHitTesting(false)
            }
        case "Summary":
            if let record = store.state.workouts.first { NavigationStack { WorkoutSummaryView(workoutID: record.id) }.emberScreen() }
        default: live
        }
    }
    private var live: some View {
        let phases = WorkoutKind.walkRun.phases
        let kind: PhaseKind = page == "Warm-up" ? .warmUp : page == "Walk" ? .walk : .jog
        let index = phases.firstIndex(where: { $0.resolvedKind == kind }) ?? 0
        let elapsed = phases.prefix(index).reduce(0) { $0 + $1.seconds } + 15
        let session = ActiveSession(startedAt: now, kind: .walkRun, accumulated: elapsed,
                                    resumedAt: page == "Paused" ? nil : now, options: WorkoutOptions(mode: .indoor))
        return NavigationStack {
            ActiveWorkoutPanel(session: session, date: now)
                .safeAreaInset(edge: .bottom) {
                    WorkoutSessionControls(session: session, date: now, finish: {}, options: {})
                        .padding(20).background { CanvasBarBackground() }
                }
                .toolbar { ToolbarItem(placement: .principal) { WorkoutLiveTitle(session: session, date: now) } }
        }.emberScreen().allowsHitTesting(false)
    }
}
