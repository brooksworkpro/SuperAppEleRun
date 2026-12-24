import CoreMotion
import Foundation
import Observation

/// A lack of callbacks is never proof that the phone stopped. A positive still
/// classification, pedometer stop event, or successful zero-step query is.
@MainActor @Observable
final class WorkoutMotion {
    var status = "Motion starts with your workout"
    var stationary = false
    var moving = false
    var changedAt: Date?
    var lastStepAt: Date?
    var pedometerPaused = false
    var onChange: (() -> Void)?
    struct Sensors {
        let activity = CMMotionActivityManager()
        let pedometer = CMPedometer()
    }
    /// Created when a workout first needs them: creating them can already make iOS ask for access.
    @ObservationIgnored private(set) var sensors: Sensors?
    private var running = false
    private var steps = 0
    private var generation = UUID()
    private var startedAt: Date?
    private var lastQueryAt = Date.distantPast
    private var queryInFlight = false
    private var confirmedNoStepsAt: Date?
    private var receivedEvidence = false
    private var lastDiagnostic: String?

    var recentlyStepping: Bool { lastStepAt.map { Date.now.timeIntervalSince($0) < 3 } ?? false }
    var stopped: Bool {
        let noSteps = confirmedNoStepsAt.map { Date.now.timeIntervalSince($0) < 6 } ?? false
        return !recentlyStepping && (pedometerPaused || stationary || noSteps)
    }
    var onFoot: Bool {
        recentlyStepping || (moving && !pedometerPaused && confirmedNoStepsAt == nil)
    }

    func start() {
        guard !running else { return }
        let permission = CMMotionActivityManager.authorizationStatus()
        guard permission != .denied, permission != .restricted else {
            diagnostic("permission", message: "Allow Motion & Fitness in Settings for auto-pause")
            return
        }
        guard CMMotionActivityManager.isActivityAvailable() || CMPedometer.isStepCountingAvailable() else {
            diagnostic("hardware", message: "Motion detection is unavailable · pause manually")
            return
        }
        running = true
        startedAt = .now
        generation = UUID()
        let token = generation
        let sensors = self.sensors ?? Sensors()
        self.sensors = sensors
        status = "Waiting for motion · carry your iPhone"
        if CMMotionActivityManager.isActivityAvailable() {
            // Hardware callbacks must enter Sendable, not an implicitly isolated
            // closure. Only scalar snapshots cross into the main actor.
            sensors.activity.startActivityUpdates(to: .main) { @Sendable [weak self] value in
                guard let value, value.confidence != .low else { return }
                let still = value.stationary && !value.automotive && !value.cycling
                let foot = (value.walking || value.running) && !value.automotive
                Task { @MainActor in
                    guard let self, self.running, self.generation == token else { return }
                    self.stationary = still
                    self.moving = foot
                    self.changedAt = .now
                    if foot { self.confirmedNoStepsAt = nil }
                    self.evidenceReceived()
                    self.onChange?()
                }
            }
        }
        if CMPedometer.isStepCountingAvailable() {
            sensors.pedometer.startUpdates(from: .now) { @Sendable [weak self] value, error in
                let count = value?.numberOfSteps.intValue
                let errorCode = (error as NSError?)?.code
                Task { @MainActor in
                    guard let self, self.running, self.generation == token else { return }
                    if let count {
                        if count > self.steps { self.stepDetected() }
                        self.steps = count
                        self.evidenceReceived()
                        self.onChange?()
                    } else if let errorCode {
                        self.diagnostic("steps-\(errorCode)", message: "Step updates unavailable · check Motion & Fitness access")
                    }
                }
            }
        }
        if CMPedometer.isPedometerEventTrackingAvailable() {
            sensors.pedometer.startEventUpdates { @Sendable [weak self] event, error in
                let paused = event.map { $0.type == .pause }
                let errorCode = (error as NSError?)?.code
                Task { @MainActor in
                    guard let self, self.running, self.generation == token else { return }
                    if let paused {
                        self.pedometerPaused = paused
                        if !paused { self.stepDetected() }
                        self.evidenceReceived()
                        self.onChange?()
                    } else if let errorCode {
                        self.diagnostic("events-\(errorCode)", message: "Motion stop events unavailable · checking step counts")
                    }
                }
            }
        }
    }

    /// Called by the existing workout clock. A rolling query supplies explicit
    /// zero-step evidence even when event-based callbacks never report a stop.
    func refresh() {
        guard running, let startedAt, let sensors else { return }
        let now = Date.now
        let permission = CMMotionActivityManager.authorizationStatus()
        if permission == .denied || permission == .restricted {
            diagnostic("permission", message: "Allow Motion & Fitness in Settings for auto-pause")
            stationary = false; moving = false; pedometerPaused = false
            confirmedNoStepsAt = nil; lastStepAt = nil
            return
        }
        if !receivedEvidence && now.timeIntervalSince(startedAt) >= 15 {
            diagnostic("no-updates", message: "No motion updates received · check Motion & Fitness access and carry your iPhone")
        }
        guard CMPedometer.isStepCountingAvailable(), !queryInFlight,
              now.timeIntervalSince(startedAt) >= 4, now.timeIntervalSince(lastQueryAt) >= 2 else { return }
        queryInFlight = true
        lastQueryAt = now
        let token = generation
        sensors.pedometer.queryPedometerData(from: now.addingTimeInterval(-4), to: now) { @Sendable [weak self] value, error in
            let count = value?.numberOfSteps.intValue
            let end = value?.endDate
            let errorCode = (error as NSError?)?.code
            Task { @MainActor in
                guard let self, self.running, self.generation == token else { return }
                self.queryInFlight = false
                if let count, let end, Date.now.timeIntervalSince(end) < 6 {
                    self.evidenceReceived()
                    // Ignore a zero-step result requested before a newer live step.
                    if count == 0 && (self.lastStepAt.map { $0 <= end } ?? true) {
                        self.confirmedNoStepsAt = end
                    } else if count > 0 {
                        self.confirmedNoStepsAt = nil
                        self.pedometerPaused = false
                        self.lastStepAt = end
                    }
                    self.onChange?()
                } else {
                    self.confirmedNoStepsAt = nil
                    self.diagnostic("query-\(errorCode ?? -1)", message: "Recent step data unavailable · using motion stop events")
                }
            }
        }
    }

    private func stepDetected() {
        lastStepAt = .now
        confirmedNoStepsAt = nil
        pedometerPaused = false
        stationary = false
    }

    private func evidenceReceived() {
        receivedEvidence = true
        status = "Motion-first auto-pause · GPS is optional · carry your iPhone"
        lastDiagnostic = nil
    }

    private func diagnostic(_ reason: String, message: String) {
        status = message
        guard lastDiagnostic != reason else { return }
        lastDiagnostic = reason
        NSLog("EleRun auto-pause: %@", reason)
    }

    func stop() {
        running = false
        generation = UUID()
        sensors?.activity.stopActivityUpdates()
        sensors?.pedometer.stopUpdates()
        sensors?.pedometer.stopEventUpdates()
        stationary = false; moving = false; changedAt = nil; lastStepAt = nil
        pedometerPaused = false; steps = 0; startedAt = nil
        confirmedNoStepsAt = nil; receivedEvidence = false; queryInFlight = false
        lastQueryAt = .distantPast; lastDiagnostic = nil
    }
}
