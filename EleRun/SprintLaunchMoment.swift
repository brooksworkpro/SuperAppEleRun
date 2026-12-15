import SwiftUI

/// Ephemeral scene state only: foregrounding never replays a cold launch.
struct SprintLaunchGate<Content: View>: View {
    let skip: Bool
    private let content: (Bool) -> Content
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase: Phase
    private enum Phase { case mark, fading, ready }

    init(skip: Bool, @ViewBuilder content: @escaping (Bool) -> Content) {
        self.skip = skip
        self.content = content
        // Recovery is loaded synchronously before this gate is created.
        _phase = State(initialValue: skip ? .ready : .mark)
    }

    var body: some View {
        ZStack {
            content(phase == .ready)
                .opacity(phase == .mark ? 0 : 1)
                .allowsHitTesting(phase == .ready)
                .accessibilityHidden(phase != .ready)
            if phase == .mark {
                SprintLaunchMoment(reduceMotion: reduceMotion, finished: revealApp)
                    .transition(.opacity).zIndex(1)
            }
        }
        .background(Color.black.ignoresSafeArea())
        .onChange(of: skip) { _, skip in if skip { finishImmediately() } }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { finishImmediately() }
        }
        .onOpenURL { _ in finishImmediately() }
        .onChange(of: StartRequest.shared.count, initial: true) { _, count in if count > 0 { finishImmediately() } }
    }

    private func revealApp() {
        guard phase == .mark else { return }
        withAnimation(.easeInOut(duration: 0.22)) { phase = .fading } completion: {
            phase = .ready
        }
    }

    private func finishImmediately() {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { phase = .ready }
    }
}

struct SprintLaunchMoment: View {
    let reduceMotion: Bool
    let finished: () -> Void
    @State private var started = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if reduceMotion { SprintMark(height: 144) }
            else { animatedMark }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .task { await playOnce() }
    }

    private var animatedMark: some View {
        SprintMark(height: 144)
            .keyframeAnimator(initialValue: MarkMotion(), trigger: started) { _, motion in
                SprintMark(height: 144, letterOffset: motion.letterOffset,
                           letterOpacity: motion.letterOpacity,
                           dotScale: motion.dotScale, dotOpacity: motion.dotOpacity)
            } keyframes: { _ in
                KeyframeTrack(\.letterOffset) {
                    SpringKeyframe(0, duration: 0.45, spring: .init(duration: 0.45, bounce: 0.12))
                }
                KeyframeTrack(\.letterOpacity) { LinearKeyframe(1, duration: 0.22) }
                KeyframeTrack(\.dotOpacity) {
                    LinearKeyframe(0, duration: 0.45)
                    LinearKeyframe(1, duration: 0.07)
                }
                KeyframeTrack(\.dotScale) {
                    LinearKeyframe(0.55, duration: 0.45)
                    SpringKeyframe(1, duration: 0.10)
                    CubicKeyframe(1.16, duration: 0.10)
                    CubicKeyframe(1, duration: 0.10)
                    CubicKeyframe(1.1, duration: 0.10)
                    CubicKeyframe(1, duration: 0.10)
                }
            }
    }

    @MainActor private func playOnce() async {
        guard !started else { return }
        started = true
        do {
            if reduceMotion {
                try await Task.sleep(for: .milliseconds(1100))
            } else {
                try await Task.sleep(for: .milliseconds(550))
                if !reduceMotion { AppHaptics.launchBeat() }
                try await Task.sleep(for: .milliseconds(200))
                if !reduceMotion { AppHaptics.launchBeat() }
                try await Task.sleep(for: .milliseconds(350))
            }
            try Task.checkCancellation()
            finished()
        } catch { /* The moment was removed; never replay or deliver late feedback. */ }
    }

    private struct MarkMotion {
        var letterOffset: CGFloat = -40
        var letterOpacity: Double = 0
        var dotScale: CGFloat = 0.55
        var dotOpacity: Double = 0
    }
}
