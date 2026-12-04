import SwiftUI

/// An in-app touch lock only. It does not lock the iPhone or alter recording.
struct WorkoutTouchLockView: View {
    let session: ActiveSession
    let unlock: () -> Void
    @State private var pressingUnlock = false

    var body: some View {
        VStack(spacing: 24) {
            Spacer(minLength: 16)
            Image(systemName: "lock.fill")
                .font(.largeTitle).foregroundStyle(RunStyle.orange)
                .accessibilityHidden(true)
            TimelineView(.periodic(from: .now, by: 1)) { context in
                clock(at: context.date)
            }
            HStack(spacing: 20) {
                Label(session.isPaused ? "Paused" : "Recording",
                      systemImage: session.isPaused ? "pause.fill" : "circle.fill")
                Label(session.options?.voice == true ? "Voice on" : "Voice off",
                      systemImage: session.options?.voice == true ? "speaker.wave.2" : "speaker.slash")
            }
            .font(.subheadline).foregroundStyle(.secondary)
            .accessibilityElement(children: .combine)
            Spacer(minLength: 16)
        }
        .padding(24).frame(maxWidth: .infinity, maxHeight: .infinity)
        .safeAreaInset(edge: .bottom) { unlockControl.padding(24) }
        .accessibilityIdentifier("workout.lockedScreen")
    }

    private func clock(at date: Date) -> some View {
        let elapsed = session.elapsed(at: date)
        let phase = session.phase(at: date)
        let completed = elapsed >= session.totalSeconds
        let remaining = WorkoutRecord.clock(ceil(max(0, phase.0.seconds - phase.1)))
        return VStack(spacing: 12) {
            Text(completed ? "Workout complete" : phase.0.title)
                .font(.title2.bold()).multilineTextAlignment(.center)
            Text(remaining)
                .font(.system(size: 64, weight: .light)).monospacedDigit()
                .minimumScaleFactor(0.6).lineLimit(1)
                .accessibilityLabel("Time remaining in this phase")
                .accessibilityValue(remaining)
            Text("\(WorkoutRecord.clock(elapsed)) total elapsed")
                .font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
            ProgressView(value: elapsed, total: max(1, session.totalSeconds))
                .tint(RunStyle.orange).padding(.top, 12)
                .accessibilityLabel("Workout progress")
        }
    }

    private var unlockControl: some View {
        VStack(spacing: 12) {
            Text("Touch controls are locked.")
                .font(.caption).foregroundStyle(.secondary)
            Label("Hold to unlock", systemImage: "lock.open")
                .font(.headline).frame(maxWidth: .infinity, minHeight: 60)
                .foregroundStyle(.white).background(RunStyle.orange, in: Capsule())
                .opacity(pressingUnlock ? 0.7 : 1)
                .contentShape(Capsule())
                .onLongPressGesture(minimumDuration: 1.2, maximumDistance: 30,
                                    perform: unlock, onPressingChanged: { pressingUnlock = $0 })
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Unlock workout screen")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { unlock() }
                .accessibilityIdentifier("workout.unlock")
        }
    }
}
