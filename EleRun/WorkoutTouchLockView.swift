import SwiftUI

/// An in-app touch lock only. It does not lock the iPhone or alter recording.
struct WorkoutTouchLockView: View {
    let session: ActiveSession
    let unlock: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var unlockStartedAt: Date?
    @State private var rowsHeight: CGFloat = 0
    private static let unlockHoldDuration: TimeInterval = 1.2

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    VStack(spacing: 24) {
                        WorkoutSessionBar(session: session, date: context.date).staysBesideCountdown()
                        Spacer(minLength: 16)
                        if !typeSize.isAccessibilitySize {
                            Image(systemName: "lock.fill").font(RunType.title)
                                .foregroundStyle(RunStyle.accentText).accessibilityHidden(true).staysBesideCountdown()
                        }
                        // 152 for the padding, the gaps and the progress line.
                        WorkoutPhaseHero(session: session, date: context.date, showsNext: false,
                                         room: geometry.size.height - rowsHeight - 152)
                        recordingLabels(at: context.date).staysBesideCountdown()
                        Spacer(minLength: 16)
                    }
                    .frame(minHeight: max(0, geometry.size.height - 40)).padding(20)
                }
            }.scrollBounceBehavior(.basedOnSize)
                .onPreferenceChange(CountdownNeighborsKey.self) { rowsHeight = $0 }
        }
        .safeAreaInset(edge: .bottom) {
            unlockControl.padding(24).dynamicTypeSize(...DynamicTypeSize.accessibility1)
                // Large text can scroll under the button.
                .background { if typeSize.isAccessibilitySize { CanvasBarBackground() } }
        }
        .accessibilityIdentifier("workout.lockedScreen")
    }

    private func recordingLabels(at date: Date) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 20) { labels(at: date) }
            VStack(spacing: 12) { labels(at: date) }
        }
        .font(RunType.subheadline).foregroundStyle(RunStyle.secondaryText)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func labels(at date: Date) -> some View {
        if session.elapsed(at: date) < session.totalSeconds {
            Label(session.isPaused ? "Paused" : "Recording",
                  systemImage: session.isPaused ? "pause.fill" : "circle.fill")
        }
        Label(session.options?.voice == true ? "Voice on" : "Voice off",
              systemImage: session.options?.voice == true ? "speaker.wave.2" : "speaker.slash")
    }

    private var unlockControl: some View {
        VStack(spacing: 12) {
            Text("Touch controls are locked.")
                .font(.caption).foregroundStyle(.secondary)
            Label("Hold to unlock", systemImage: "lock.open")
                .font(.headline).frame(maxWidth: .infinity, minHeight: 60)
                .foregroundStyle(.black).background { unlockBackground }
                .contentShape(Capsule())
                .onLongPressGesture(minimumDuration: Self.unlockHoldDuration, maximumDistance: 30,
                                    perform: {
                                        AppHaptics.holdSucceeded()
                                        unlock()
                                    }, onPressingChanged: updateUnlockPress)

                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Unlock workout screen")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { unlock() }
                .accessibilityIdentifier("workout.unlock")
        }
        .onDisappear { unlockStartedAt = nil }
    }

    private var unlockBackground: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: unlockStartedAt == nil)) { context in
            let elapsed = unlockStartedAt.map { max(0, context.date.timeIntervalSince($0)) } ?? 0
            let progress = CGFloat(min(1, elapsed / Self.unlockHoldDuration))
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    RunStyle.orange
                    Rectangle().fill(.white.opacity(0.65))
                        .frame(width: geometry.size.width * progress)
                }
            }
        }
        .clipShape(Capsule()).allowsHitTesting(false).accessibilityHidden(true)
    }

    private func updateUnlockPress(_ isPressing: Bool) {
        if isPressing {
            guard unlockStartedAt == nil else { return }
            unlockStartedAt = .now
            AppHaptics.holdStarted()
        } else {
            unlockStartedAt = nil
        }
    }
}
