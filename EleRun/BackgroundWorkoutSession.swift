import Foundation
import HealthKit

/// On iOS 26+, an authorized workout session runs for every workout and fitness check: it keeps
/// indoor coaching going while the phone is locked and, with a live workout builder, reads heart
/// rate from a connected sensor (AirPods Pro 3, Powerbeats Pro 2, Bluetooth heart rate straps).
/// It never saves: the builder's workout is always discarded, and saving to Apple Health stays the
/// person's export choice. HealthKit itself saves the sensor's heart rate samples to Health.
@available(iOS 26, *)
@MainActor
final class BackgroundWorkoutSession: NSObject, HKWorkoutSessionDelegate, HKLiveWorkoutBuilderDelegate {
    struct Setup: Equatable {
        var mode: RecordingMode
        var walking: Bool
        /// Collect live heart rate. Off when the person stopped using Apple Health in EleRun.
        var heartRate: Bool
    }

    private var session: HKWorkoutSession?
    private var builder: HKLiveWorkoutBuilder?
    private var setup: Setup?
    private var started = false
    private var collecting = false
    /// Whether this launch has opened a session. A new one replaces whatever was left behind.
    private static var hasOpened = false
    var onFailure: (() -> Void)?
    var onHeartRate: ((HeartReading) -> Void)?
    /// A started session that collects heart rate.
    var readsHeartRate: Bool { started && builder != nil }

    static func isAuthorized(_ health: HKHealthStore) -> Bool {
        HKHealthStore.isHealthDataAvailable()
            && health.authorizationStatus(for: HKObjectType.workoutType()) == .sharingAuthorized
    }

    /// Prepares before the start so a heart rate sensor has time to connect. Nothing is
    /// recorded until `start`. False without workout access.
    @discardableResult
    func prepare(health: HKHealthStore, setup: Setup) -> Bool {
        if session != nil, self.setup == setup { return true }
        guard !started else { return false }
        end()
        guard Self.isAuthorized(health) else { return false }
        do {
            let config = HKWorkoutConfiguration()
            config.activityType = setup.walking ? .walking : .running
            config.locationType = setup.mode == .outdoor ? .outdoor : .indoor
            let session = try HKWorkoutSession(healthStore: health, configuration: config)
            session.delegate = self
            if setup.heartRate {
                let builder = session.associatedWorkoutBuilder()
                let source = HKLiveWorkoutDataSource(healthStore: health, workoutConfiguration: config)
                // Heart rate only; nothing else is collected.
                for type in source.typesToCollect { source.disableCollection(for: type) }
                source.enableCollection(for: HKQuantityType(.heartRate), predicate: nil)
                builder.dataSource = source
                builder.delegate = self
                self.builder = builder
            }
            Self.hasOpened = true
            self.session = session
            self.setup = setup
            session.prepare()
            return true
        } catch {
            return false
        }
    }

    /// Starts the prepared session, preparing it now when it wasn't (or was for another setup).
    func start(health: HKHealthStore, setup: Setup, at date: Date = .now) {
        guard !started else { return }
        guard prepare(health: health, setup: setup), let session else {
            onFailure?()
            return
        }
        started = true
        session.startActivity(with: date)
        if let builder {
            collecting = true
            Task {
                do { try await builder.beginCollection(at: date) }
                catch { NSLog("EleRun live heart rate collection did not start.") }
            }
        }
    }

    static func requestTypes(heartRate: Bool) -> (share: Set<HKSampleType>, read: Set<HKObjectType>) {
        ([HKObjectType.workoutType()], heartRate ? [HKQuantityType(.heartRate)] : [])
    }

    /// Whether the optional request (workout access, plus heart rate reading) hasn't been answered.
    static func needsRequest(health: HKHealthStore, heartRate: Bool) async -> Bool {
        guard HKHealthStore.isHealthDataAvailable() else { return false }
        let types = requestTypes(heartRate: heartRate)
        return (try? await health.statusForAuthorizationRequest(toShare: types.share, read: types.read)) == .shouldRequest
    }

    static func requestAccess(health: HKHealthStore, heartRate: Bool) async {
        guard await needsRequest(health: health, heartRate: heartRate) else { return }
        let types = requestTypes(heartRate: heartRate)
        do { try await health.requestAuthorization(toShare: types.share, read: types.read) }
        catch { NSLog("EleRun workout session permission was not granted.") }
    }

    func setPaused(_ paused: Bool) {
        guard started else { return }
        if paused { session?.pause() } else { session?.resume() }
    }

    /// Ends the session (prepared or started) and discards the builder's workout.
    func end(at date: Date = .now) {
        let session = self.session, builder = self.builder, collecting = self.collecting
        self.session = nil
        self.builder = nil
        setup = nil
        started = false
        self.collecting = false
        session?.end()
        if let builder { Task { await LiveHeartRate.close(builder, collecting: collecting, at: date) } }
    }

    /// iOS keeps the session of an app that was closed without ending it, and goes on showing a
    /// workout in progress. Each launch ends what the last one left; nothing is saved. The
    /// workout itself is EleRun's own checkpoint and opens a new session when it resumes.
    static func endLeftover(health: HKHealthStore) async {
        guard isAuthorized(health), !hasOpened,
              let session = try? await health.recoverActiveWorkoutSession(),
              !hasOpened, session.type == .primary else { return }
        let builder = session.associatedWorkoutBuilder(), collecting = session.startDate != nil
        session.end()
        await LiveHeartRate.close(builder, collecting: collecting, at: .now)
    }

    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState,
                                    from fromState: HKWorkoutSessionState, date: Date) { }
    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: any Error) {
        Task { @MainActor in self.onFailure?() }
    }

    nonisolated func workoutBuilder(_ workoutBuilder: HKLiveWorkoutBuilder, didCollectDataOf collectedTypes: Set<HKSampleType>) {
        let type = HKQuantityType(.heartRate)
        guard collectedTypes.contains(type),
              let statistics = workoutBuilder.statistics(for: type),
              let quantity = statistics.mostRecentQuantity(),
              let interval = statistics.mostRecentQuantityDateInterval() else { return }
        let reading = HeartReading(date: interval.end, bpm: quantity.doubleValue(for: .count().unitDivided(by: .minute())))
        Task { @MainActor in self.onHeartRate?(reading) }
    }
    nonisolated func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) { }
}

@available(iOS 26, *)
extension HKLiveWorkoutBuilder: DiscardOnlyWorkoutBuilder { }
