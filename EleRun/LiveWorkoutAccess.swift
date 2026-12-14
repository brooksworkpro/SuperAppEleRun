import SwiftUI

/// iOS 26+: the optional request for workout access (locked-screen coaching indoors) and heart
/// rate reading for live heart rate. Shown until answered; Start never waits for it.
@available(iOS 26, *)
struct LiveWorkoutAccessPrompt: View {
    @Environment(EleRunStore.self) private var store
    var mode: RecordingMode? = nil
    @State private var unanswered = false

    private var heartRate: Bool { store.preferences.healthRequested != false }
    private var title: String {
        if mode == .indoor {
            return heartRate ? "Allow locked-screen coaching and live heart rate (optional)" : "Allow locked-screen coaching (optional)"
        }
        return "Allow live heart rate (optional)"
    }

    var body: some View {
        Group {
            // Outdoors and in checks the request is only for heart rate.
            if unanswered, mode == .indoor || heartRate {
                VStack(alignment: .leading, spacing: Space.x8) {
                    Button(title) {
                        Task {
                            await BackgroundWorkoutSession.requestAccess(health: store.health.store, heartRate: heartRate)
                            await check()
                        }
                    }.font(.subheadline)
                    Text(heartRate
                         ? "You can start without this. Heart rate needs AirPods Pro 3, Powerbeats Pro 2 or a Bluetooth heart rate strap."
                         : "You can start without this. Keep the app open if needed.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .task(id: heartRate) { await check() }
    }

    private func check() async {
        unanswered = await BackgroundWorkoutSession.needsRequest(health: store.health.store, heartRate: heartRate)
    }
}
