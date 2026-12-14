import HealthKit
import SwiftUI
import WatchKit

/// EleRun on Apple Watch: live heart rate, wrist taps and an at-a-glance screen for workouts
/// and fitness checks started on iPhone. The iPhone stays in charge of the plan, GPS, coaching
/// and saving.
@main
struct EleRunWatchApp: App {
    @WKApplicationDelegateAdaptor(WatchAppDelegate.self) private var delegate

    var body: some Scene {
        WindowGroup { WatchWorkoutView() }
    }
}

@MainActor
final class WatchAppDelegate: NSObject, WKApplicationDelegate {
    /// The iPhone started a workout or check (`HKHealthStore.startWatchApp(toHandle:)`).
    func handle(_ workoutConfiguration: HKWorkoutConfiguration) {
        Task { await WatchWorkoutManager.shared.start(workoutConfiguration) }
    }
}
