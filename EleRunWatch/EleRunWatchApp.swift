import HealthKit
import SwiftUI
import WatchKit
import WatchConnectivity

/// EleRun on Apple Watch: live heart rate, wrist taps and an at-a-glance screen for workouts
/// and fitness checks started on iPhone. The iPhone stays in charge of the plan, GPS, coaching
/// and saving.
@main
struct EleRunWatchApp: App {
    @WKApplicationDelegateAdaptor(WatchAppDelegate.self) private var delegate

    init() { OfflineRun.shared.connect() }

    var body: some Scene {
        WindowGroup { WatchWorkoutView() }
    }
}

@MainActor
final class WatchAppDelegate: NSObject, WKApplicationDelegate {
    func handle(_ backgroundTasks: Set<WKRefreshBackgroundTask>) {
        for task in backgroundTasks {
            guard let transfer = task as? WKWatchConnectivityRefreshBackgroundTask else {
                task.setTaskCompletedWithSnapshot(false)
                continue
            }
            Task { @MainActor in
                defer { transfer.setTaskCompletedWithSnapshot(false) }
                let link = WCSession.default
                for _ in 0..<80 {
                    if link.activationState == .activated && !link.hasContentPending { break }
                    try? await Task.sleep(for: .milliseconds(100))
                }
                OfflineRun.shared.sync()
            }
        }
    }

    /// The iPhone started a workout or check (`HKHealthStore.startWatchApp(toHandle:)`).
    func handle(_ workoutConfiguration: HKWorkoutConfiguration) {
        Task { await WatchWorkoutManager.shared.start(workoutConfiguration) }
    }
}
