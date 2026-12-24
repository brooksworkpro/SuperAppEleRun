import Foundation
import HealthKit
import Observation
import WatchKit
import WatchConnectivity

/// The watch's primary workout session, mirrored to the iPhone. It collects heart rate only and
/// never saves: when the session ends, the builder's workout is discarded. Saving to Apple
/// Health stays the person's export choice on iPhone. HealthKit itself saves the watch's heart
/// rate samples, as it does in any watch workout.
@MainActor @Observable
final class WatchWorkoutManager: NSObject {
    static let shared = WatchWorkoutManager()

    let store = HKHealthStore()
    /// The latest screen from the iPhone.
    private(set) var screen = WatchLink.Screen(startedAt: .distantPast)
    var status: WatchLink.Status? { screen.status }
    var statusReceivedAt: Date? { screen.receivedAt }
    @ObservationIgnored private var refreshLoop: Task<Void, Never>?
    private(set) var heartRate: WatchLink.Reading?
    /// A session is running (or starting).
    private(set) var active = false
    private(set) var independent = false

    @ObservationIgnored private var session: HKWorkoutSession?
    @ObservationIgnored private var builder: HKLiveWorkoutBuilder?
    @ObservationIgnored private var collecting = false
    @ObservationIgnored private var starting = false
    /// HealthKit dropped the mirror and nothing has replaced it yet.
    @ObservationIgnored private var mirrorLost = false

    private static let shareTypes: Set<HKSampleType> = [HKObjectType.workoutType()]
    private static let readTypes: Set<HKObjectType> = [HKQuantityType(.heartRate)]

    /// Asks once for workout access and heart rate reading, the same access as on iPhone.
    func requestAccessIfNeeded() async {
        guard HKHealthStore.isHealthDataAvailable(),
              (try? await store.statusForAuthorizationRequest(toShare: Self.shareTypes, read: Self.readTypes)) == .shouldRequest
        else { return }
        do { try await store.requestAuthorization(toShare: Self.shareTypes, read: Self.readTypes) }
        catch { NSLog("EleRun watch workout access was not granted.") }
    }

    func start(_ configuration: HKWorkoutConfiguration, offline: Bool = false) async {
        guard offline || OfflineRun.shared.run == nil else { return }
        if let session {
            guard !independent, !offline else { return }
            // A start while this session runs is the iPhone reconnecting: mirror it again. EleRun
            // may have been reopened there, so take whichever screen it sends next.
            screen = WatchLink.Screen(startedAt: .now)
            await mirrorAgain(session)
            return
        }
        guard !starting else { return }
        starting = true
        defer { starting = false }
        await requestAccessIfNeeded()
        guard store.authorizationStatus(for: HKObjectType.workoutType()) == .sharingAuthorized else { return }
        do {
            let session = try HKWorkoutSession(healthStore: store, configuration: configuration)
            let builder = session.associatedWorkoutBuilder()
            let source = HKLiveWorkoutDataSource(healthStore: store, workoutConfiguration: configuration)
            // Heart rate only; nothing else is collected.
            for type in source.typesToCollect { source.disableCollection(for: type) }
            source.enableCollection(for: HKQuantityType(.heartRate), predicate: nil)
            builder.dataSource = source
            session.delegate = self
            builder.delegate = self
            self.session = session
            self.builder = builder
            screen = WatchLink.Screen(startedAt: .now)
            mirrorLost = false
            heartRate = nil
            independent = offline
            active = true
            if !offline {
                try await session.startMirroringToCompanionDevice()
                guard self.session === session else { return }
                refreshLoop = Task { [weak self] in
                    var delay = WatchLink.Screen.firstRequestDelay
                    while !Task.isCancelled {
                        do { try await Task.sleep(for: .seconds(delay)) } catch { return }
                        guard let self, self.session === session else { return }
                        self.refreshScreen()
                        delay = self.screen.nextCheck(at: .now)
                    }
                }
            }
            let start = Date.now
            session.startActivity(with: start)
            collecting = true
            try await builder.beginCollection(at: start)
        } catch {
            NSLog("EleRun watch workout did not start.")
            end()
        }
    }

    private func mirrorAgain(_ session: HKWorkoutSession) async {
        mirrorLost = false
        do { try await session.startMirroringToCompanionDevice() }
        catch {
            NSLog("EleRun watch couldn't reconnect to iPhone.")
            if self.session === session { mirrorLost = true }
        }
    }

    /// Pause and Resume send a request; the iPhone pauses its workout and the screen follows it.
    func requestPause(_ paused: Bool) {
        guard !independent, screen.canControl(at: .now) else { return }
        send(.setPaused(paused))
    }

    /// Ends the session; the iPhone ends it with its workout. Offered on the watch only when
    /// the iPhone has been out of reach for a minute, so a session can't be left running.
    func end() {
        let session = session
        close(at: .now)
        session?.end()
    }

    func iPhoneInReach(at date: Date) -> Bool {
        !screen.outOfReach(at: date)
    }

    /// Ask for the same live screen on both transports. Only HealthKit carries
    /// sensor readings and pause requests. No requests are queued for later.
    func refreshScreen(manual: Bool = false) {
        guard active, !independent, let session, screen.needsRefresh(at: .now),
              let request = screen.request(at: .now, manual: manual),
              let data = WatchLink.encode(request) else { return }
        send(request)
        guard WCSession.isSupported() else { return }
        let link = WCSession.default
        guard link.activationState == .activated, link.isReachable else { return }
        link.sendMessageData(data, replyHandler: { [weak self] reply in
            guard let message = WatchLink.decode(reply) else { return }
            Task { @MainActor in
                guard let self, self.session === session, !self.independent else { return }
                self.received(message, backup: true)
            }
        }, errorHandler: { _ in
            // Recheck on the next scheduled request, without creating a second workout.
        })
    }

    private func close(at date: Date) {
        let builder = builder, collecting = collecting
        session = nil
        self.builder = nil
        self.collecting = false
        active = false
        if independent {
            independent = false
            OfflineRun.shared.sessionEnded()
        }
        refreshLoop?.cancel()
        refreshLoop = nil
        mirrorLost = false
        screen = WatchLink.Screen(startedAt: .distantPast)
        heartRate = nil
        if let builder { Task { await WorkoutBuilderClosing.close(builder, collecting: collecting, at: date) } }
    }

    private func received(_ message: WatchLink.Message, backup: Bool = false) {
        guard !independent else { return }
        switch message {
        case .status(let new):
            guard let tap = screen.accept(new, backup: backup, at: .now) else { return }
            // Mirror again only once the iPhone answers with a live workout: mirroring opens
            // EleRun there, and without a workout it would end this session.
            if !backup { mirrorLost = false }
            else if mirrorLost, let session { Task { await mirrorAgain(session) } }
            switch tap {
            case .none: break
            case .phase: WKInterfaceDevice.current().play(.directionUp)
            case .hardEffort: WKInterfaceDevice.current().play(.notification)
            }
        case .end:
            end()
        case .heartRate, .setPaused, .requestStatus:
            break
        }
    }

    private func measured(_ reading: WatchLink.Reading) {
        heartRate = reading
        if independent { OfflineRun.shared.add(reading) }
        else { send(.heartRate([reading])) }
    }

    private func send(_ message: WatchLink.Message) {
        guard let session, let data = WatchLink.encode(message) else { return }
        Task {
            do { try await session.sendToRemoteWorkoutSession(data: data) }
            catch { NSLog("EleRun watch couldn't reach iPhone.") }
        }
    }
}

extension WatchWorkoutManager: HKWorkoutSessionDelegate {
    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState,
                                    from fromState: HKWorkoutSessionState, date: Date) {
        guard toState == .ended else { return }
        Task { @MainActor in if self.session === workoutSession { self.close(at: date) } }
    }

    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: any Error) {
        Task { @MainActor in if self.session === workoutSession { self.end() } }
    }

    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didReceiveDataFromRemoteWorkoutSession data: [Data]) {
        let messages = data.compactMap(WatchLink.decode)
        Task { @MainActor in
            guard self.session === workoutSession else { return }
            for message in messages { self.received(message) }
        }
    }

    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didDisconnectFromRemoteDeviceWithError error: (any Error)?) {
        // The session keeps running; the screen shows the iPhone as out of reach after a minute.
        Task { @MainActor in if self.session === workoutSession { self.mirrorLost = true } }
    }
}

extension WatchWorkoutManager: HKLiveWorkoutBuilderDelegate {
    nonisolated func workoutBuilder(_ workoutBuilder: HKLiveWorkoutBuilder, didCollectDataOf collectedTypes: Set<HKSampleType>) {
        let type = HKQuantityType(.heartRate)
        guard collectedTypes.contains(type),
              let statistics = workoutBuilder.statistics(for: type),
              let quantity = statistics.mostRecentQuantity(),
              let interval = statistics.mostRecentQuantityDateInterval() else { return }
        let reading = WatchLink.Reading(date: interval.end, bpm: quantity.doubleValue(for: .count().unitDivided(by: .minute())))
        Task { @MainActor in
            guard self.builder === workoutBuilder else { return }
            self.measured(reading)
        }
    }

    nonisolated func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) { }
}

extension HKLiveWorkoutBuilder: DiscardOnlyWorkoutBuilder { }
