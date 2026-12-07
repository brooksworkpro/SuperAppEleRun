import SwiftUI
import UIKit

struct FirstRunPulseTimer: View {
    @Environment(\.dismiss) private var dismiss
    let use: (Int) -> Void
    @State private var remaining = 30
    @State private var running = false
    @State private var completed = false
    @State private var beats = 32.0
    @State private var invalid: Set<String> = []
    var body: some View {
        NavigationStack {
            FirstRunPage {
                VStack(spacing: 24) {
                    FirstRunHeading(title: "Count your pulse", subtitle: "Count each beat until the timer ends.")
                    ring
                    if completed {
                        MeasurementStepper(title: "Beats you counted", value: $beats, range: 10...65, step: 1)
                        if beats * 2 < 35 {
                            Text("That is below 35 bpm. Count again or enter your resting heart rate manually.")
                                .font(.footnote).foregroundStyle(RunStyle.secondaryText)
                        }
                    }
                }
            } actions: {
                if completed {
                    PrimaryButton(title: "Use \(Int(beats) * 2) bpm") { use(Int(beats) * 2); dismiss() }
                        .disabled(!invalid.isEmpty || beats * 2 < 35)
                } else {
                    PrimaryButton(title: running ? "Counting…" : "Start") {
                        remaining = 30; running = true
                        AppHaptics.holdStarted()
                        UIAccessibility.post(notification: .announcement, argument: "Start counting")
                    }.disabled(running)
                }
            }
            .toolbar(.visible, for: .navigationBar)
            .toolbar { ToolbarItem(placement: .topBarLeading) { AppBackButton() } }
            .navigationBarTitleDisplayMode(.inline)
            .onPreferenceChange(InvalidMeasurementsKey.self) { invalid = $0 }
            .task(id: running) { await count() }
        }.preferredColorScheme(.dark)
    }
    private var ring: some View {
        ZStack {
            Circle().stroke(RunStyle.elevated, lineWidth: 8)
            Circle().trim(from: 0, to: Double(remaining) / 30).stroke(RunStyle.orange, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 8) {
                Text("\(remaining)").font(.system(size: 80, weight: .thin)).monospacedDigit()
                Text(completed ? "Done" : "seconds").font(.footnote).foregroundStyle(RunStyle.secondaryText)
            }
        }.frame(width: 220, height: 220).padding(.vertical, 20)
            .accessibilityElement(children: .ignore).accessibilityLabel(completed ? "Stop" : "\(remaining) seconds remaining")
    }
    private func count() async {
        guard running else { return }
        let start = ContinuousClock.now
        do {
            while remaining > 0 {
                try await Task.sleep(for: .milliseconds(100))
                let elapsed = start.duration(to: .now).components.seconds
                remaining = max(0, 30 - Int(elapsed))
            }
            completed = true; running = false
            AppHaptics.holdStarted()
            UIAccessibility.post(notification: .announcement, argument: "Stop")
        } catch { }
    }
}
