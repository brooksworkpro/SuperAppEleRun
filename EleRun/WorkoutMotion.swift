import CoreMotion
import Foundation
import Observation

/// Motion classifications are state changes, not a stream of heartbeats.
/// A stationary state remains valid until the hardware reports a new state.
@MainActor @Observable
final class WorkoutMotion {
    var status = "Motion starts with your workout"
    var stationary = false
    var moving = false
    var changedAt: Date?
    var lastStepAt: Date?
    var pedometerPaused = false
    var onChange: (() -> Void)?
    private let activity = CMMotionActivityManager()
    private let pedometer = CMPedometer()
    private var running = false
    private var steps = 0

    var recentlyStepping: Bool { lastStepAt.map { Date.now.timeIntervalSince($0) < 4 } ?? false }
    var stopped: Bool { !recentlyStepping && (pedometerPaused || (stationary && !moving)) }
    var onFoot: Bool { recentlyStepping || (moving && !pedometerPaused) }

    func start() {
        guard !running else { return }
        guard CMMotionActivityManager.authorizationStatus() != .denied,
              CMMotionActivityManager.authorizationStatus() != .restricted else {
            status = "Allow Motion & Fitness in Settings for auto-pause"
            return
        }
        running = true
        if CMMotionActivityManager.isActivityAvailable() {
            // Core Motion invokes these handlers on its own queues. Explicitly
            // non-actor-isolated Sendable entry prevents a Swift 6 queue assertion
            // before the Task can hop to the main actor. Only scalar snapshots cross.
            activity.startActivityUpdates(to: .main) { @Sendable [weak self] value in
                guard let value, value.confidence != .low else { return }
                let still = value.stationary && !value.automotive && !value.cycling
                let foot = (value.walking || value.running) && !value.automotive
                Task { @MainActor in
                    guard let self, self.running else { return }
                    self.stationary = still
                    self.moving = foot
                    self.changedAt = .now
                    self.status = "Auto-pause monitors every phase · carry your iPhone"
                    self.onChange?()
                }
            }
        } else { status = "Motion detection is unavailable · pause manually" }
        if CMPedometer.isStepCountingAvailable() {
            pedometer.startUpdates(from: .now) { @Sendable [weak self] value, error in
                let count = value?.numberOfSteps.intValue
                let denied = error != nil
                Task { @MainActor in
                    guard let self, self.running else { return }
                    if let count, count > self.steps {
                        self.steps = count
                        self.lastStepAt = .now
                        self.pedometerPaused = false
                        self.onChange?()
                    } else if denied { self.status = "Motion unavailable · pause manually" }
                }
            }
        }
        if CMPedometer.isPedometerEventTrackingAvailable() {
            pedometer.startEventUpdates { @Sendable [weak self] event, _ in
                guard let event else { return }
                let paused = event.type == .pause
                Task { @MainActor in
                    guard let self, self.running else { return }
                    self.pedometerPaused = paused
                    if !paused { self.lastStepAt = .now }
                    self.onChange?()
                }
            }
        }
    }
    func stop() {
        running = false
        activity.stopActivityUpdates()
        pedometer.stopUpdates()
        pedometer.stopEventUpdates()
        stationary = false
        moving = false
        changedAt = nil
        lastStepAt = nil
        pedometerPaused = false
        steps = 0
    }
}
