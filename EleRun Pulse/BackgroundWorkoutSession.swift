import Foundation
import HealthKit

/// On iOS 26+, an authorized workout session supports indoor coaching while the phone is locked.
/// Reviewed workouts are exported separately; this session never auto-saves a second workout.
@available(iOS 26, *)
@MainActor
final class BackgroundWorkoutSession: NSObject, HKWorkoutSessionDelegate {
    private var session: HKWorkoutSession?
    var onFailure: (() -> Void)?

    func start(health: HKHealthStore, mode: RecordingMode, walking: Bool) {
        guard session == nil, HKHealthStore.isHealthDataAvailable(),
              health.authorizationStatus(for: HKObjectType.workoutType()) == .sharingAuthorized else { return }
        do {
            let config = HKWorkoutConfiguration()
            config.activityType = walking ? .walking : .running
            config.locationType = mode == .outdoor ? .outdoor : .indoor
            let session = try HKWorkoutSession(healthStore: health, configuration: config)
            session.delegate = self
            self.session = session
            session.startActivity(with: .now)
        } catch { onFailure?() }
    }
    func setPaused(_ paused: Bool) {
        if paused { session?.pause() } else { session?.resume() }
    }
    func end() { session?.end(); session = nil }
    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState,
                                    from fromState: HKWorkoutSessionState, date: Date) { }
    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: any Error) {
        Task { @MainActor in self.onFailure?() }
    }
}
