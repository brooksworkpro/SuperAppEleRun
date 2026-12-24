import Foundation
import HealthKit
import Observation
import WatchConnectivity
import os

/// When the iPhone uses the Apple Watch for live heart rate, and what it does when the watch
/// doesn't start within 10 seconds or drops: the iPhone's own sources take over, a short note
/// shows, and one more watch start is tried. Pure, no HealthKit. It has no action that pauses
/// or ends the iPhone workout: the watch never costs the person their workout.
struct WatchLinkPolicy: Equatable {
    enum State: Equatable {
        case idle
        /// The watch app was asked to start; the iPhone's own session waits, prepared.
        case starting
        case connected
        /// The iPhone's own sources run while one more watch start is tried.
        case reconnecting
        /// The iPhone's own sources run; the watch is used again if it connects on its own.
        case fallback
    }

    enum Event: Equatable { case begin, connected, timedOut, dropped, end }

    enum Action: Equatable {
        /// Ask the watch to start (or mirror its running session again), with a 10-second limit.
        case startWatchApp
        /// The watch is the live source: the iPhone's own workout session isn't used.
        case useWatch
        /// The iPhone's own sources: the iOS 26+ workout session, then the Apple Health lookup.
        case useIPhoneSources
        /// The workout ended on iPhone: end the watch's session.
        case endWatch
    }

    static let startTimeout: TimeInterval = 10
    static let notStarted = "Apple Watch didn’t connect · using other heart rate sources"
    static let disconnected = "Apple Watch disconnected · using other heart rate sources"

    private(set) var state: State = .idle
    /// The short note on the workout or check screen.
    private(set) var status: String?

    var waitsForWatch: Bool { state == .starting || state == .reconnecting }

    mutating func handle(_ event: Event) -> [Action] {
        switch (state, event) {
        case (.idle, .end):
            return []
        case (_, .end):
            state = .idle
            status = nil
            return [.endWatch]
        case (.idle, .begin):
            state = .starting
            return [.startWatchApp]
        case (.starting, .connected), (.reconnecting, .connected), (.fallback, .connected):
            state = .connected
            status = nil
            return [.useWatch]
        case (.starting, .timedOut), (.starting, .dropped):
            state = .reconnecting
            status = Self.notStarted
            return [.useIPhoneSources, .startWatchApp]
        case (.connected, .dropped):
            state = .reconnecting
            status = Self.disconnected
            return [.useIPhoneSources, .startWatchApp]
        case (.reconnecting, .timedOut), (.reconnecting, .dropped):
            state = .fallback
            return []
        default:
            return []
        }
    }
}

/// The iPhone's side of the Apple Watch app. The iPhone stays in charge of the plan, GPS,
/// coaching and saving; the watch runs the primary workout session, mirrors it here, and sends
/// heart rate and pause requests. Nothing here saves to Apple Health: the watch discards its
/// builder's workout, and saving stays the export choice on iPhone.
@MainActor @Observable
final class WatchWorkoutLink: NSObject {
    static let shared = WatchWorkoutLink()

    struct Handlers {
        var reading: @MainActor (HeartReading) -> Void
        var useWatch: @MainActor () -> Void
        var useIPhoneSources: @MainActor () -> Void
        var setPaused: @MainActor (Bool) -> Void
    }

    private(set) var policy = WatchLinkPolicy()
    var transferNote: String?
    /// WatchConnectivity also answers read-only live screen requests when mirroring is quiet.
    private(set) var watchAppInstalled = false
    /// The short note while the watch didn't start or dropped.
    var status: String? { policy.status }
    var connected: Bool { policy.state == .connected }

    @ObservationIgnored private var health: HKHealthStore?
    @ObservationIgnored private var walking = true
    @ObservationIgnored private var outdoor = true
    @ObservationIgnored private var handlers: Handlers?
    @ObservationIgnored private var token: UUID?
    @ObservationIgnored private var mirrored: HKWorkoutSession?
    @ObservationIgnored private var attempt = 0
    // WCSession calls its reply handler on a background queue. Take one
    // consistent snapshot there without moving the callback across actors.
    nonisolated private let screens = OSAllocatedUnfairLock(
        initialState: (latest: WatchLink.Status?.none, ended: UUID?.none, idle: false))
    private var latest: WatchLink.Status? { screens.withLock { $0.latest } }
    @ObservationIgnored private var lastSent: WatchLink.Status?

    /// At every launch: watch for mirrored sessions and learn whether the watch has EleRun.
    func configure(health: HKHealthStore) {
        guard HKHealthStore.isHealthDataAvailable(), self.health == nil else { return }
        self.health = health
        health.workoutSessionMirroringStartHandler = { session in
            Task { @MainActor in WatchWorkoutLink.shared.mirroringStarted(session) }
        }
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
    }

    /// Starts the watch app for a workout or check. Nil when no paired watch has EleRun: the
    /// caller then goes on exactly as without a watch. Only one workout or check runs at a
    /// time, so a new one takes over the link from any that didn't end it.
    func begin(walking: Bool, outdoor: Bool, handlers: Handlers) -> UUID? {
        guard health != nil, watchAppInstalled else { return nil }
        if let token { end(token) }
        let token = UUID()
        self.token = token
        self.walking = walking
        self.outdoor = outdoor
        self.handlers = handlers
        policy = WatchLinkPolicy()
        perform(policy.handle(.begin))
        return token
    }

    /// The latest screen for the watch. Sent when it changes and every 10 seconds.
    func update(_ status: WatchLink.Status, token: UUID) {
        guard token == self.token else { return }
        var status = status
        status.linkID = token
        screens.withLock { [status] in $0.latest = status }
        guard connected, let mirrored else { return }
        if let lastSent, lastSent.showsSame(as: status),
           status.sentAt.timeIntervalSince(lastSent.sentAt) < WatchLink.statusInterval { return }
        lastSent = status
        send(.status(status), to: mirrored)
    }

    /// The workout or check ended on iPhone: the watch ends its session too.
    func end(_ token: UUID) {
        guard token == self.token else { return }
        perform(policy.handle(.end))
        screens.withLock { $0.latest = nil; $0.ended = token }
        self.token = nil
        handlers = nil
        lastSent = nil
        attempt += 1
    }

    /// Whether no workout is open on this iPhone, for a watch that asks about an old one.
    func noteIdle(_ idle: Bool) { screens.withLock { $0.idle = idle } }

    private func perform(_ actions: [WatchLinkPolicy.Action]) {
        for action in actions {
            switch action {
            case .startWatchApp: startWatchApp()
            case .useWatch: handlers?.useWatch()
            case .useIPhoneSources: handlers?.useIPhoneSources()
            case .endWatch: endWatch()
            }
        }
    }

    private func startWatchApp() {
        guard let health else { return }
        attempt += 1
        let attempt = attempt
        let walking = walking, outdoor = outdoor
        Task {
            let configuration = HKWorkoutConfiguration()
            configuration.activityType = walking ? .walking : .running
            configuration.locationType = outdoor ? .outdoor : .indoor
            do { try await health.startWatchApp(toHandle: configuration) }
            catch {
                NSLog("EleRun couldn't start the Apple Watch app.")
                timedOut(attempt)
            }
        }
        Task {
            try? await Task.sleep(for: .seconds(WatchLinkPolicy.startTimeout))
            timedOut(attempt)
        }
    }

    private func timedOut(_ attempt: Int) {
        guard attempt == self.attempt, policy.waitsForWatch else { return }
        perform(policy.handle(.timedOut))
    }

    private func mirroringStarted(_ session: HKWorkoutSession) {
        guard let token else {
            // No workout on iPhone uses it (for example, left from before EleRun relaunched).
            send(.end, to: session)
            session.end()
            return
        }
        mirrored = session
        session.delegate = self
        lastSent = nil
        perform(policy.handle(.connected))
        if let latest { update(latest, token: token) }
    }

    private func lost(_ session: HKWorkoutSession) {
        guard session === mirrored, token != nil else { return }
        mirrored = nil
        perform(policy.handle(.dropped))
    }

    private func received(_ messages: [WatchLink.Message], from session: HKWorkoutSession) {
        guard session === mirrored, connected, let handlers else { return }
        for message in messages {
            switch message {
            case .heartRate(let readings):
                for reading in readings { handlers.reading(HeartReading(date: reading.date, bpm: reading.bpm)) }
            case .setPaused(let paused):
                handlers.setPaused(paused)
            case .requestStatus(let requested):
                if let latest, requested == nil || requested == token {
                    send(.status(latest), to: session)
                }
            case .status, .end:
                break
            }
        }
    }

    private func endWatch() {
        guard let mirrored else { return }
        self.mirrored = nil
        send(.end, to: mirrored)
        mirrored.end()
    }

    private func send(_ message: WatchLink.Message, to session: HKWorkoutSession) {
        guard let data = WatchLink.encode(message) else { return }
        Task {
            do { try await session.sendToRemoteWorkoutSession(data: data) }
            catch { NSLog("EleRun couldn't reach the Apple Watch.") }
        }
    }

    nonisolated private static func watchAppInstalled(_ session: WCSession) -> Bool {
        session.activationState == .activated && session.isPaired && session.isWatchAppInstalled
    }
}

extension WatchWorkoutLink: HKWorkoutSessionDelegate {
    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState,
                                    from fromState: HKWorkoutSessionState, date: Date) {
        guard toState == .ended || toState == .stopped else { return }
        Task { @MainActor in self.lost(workoutSession) }
    }

    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: any Error) {
        Task { @MainActor in self.lost(workoutSession) }
    }

    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didDisconnectFromRemoteDeviceWithError error: (any Error)?) {
        Task { @MainActor in self.lost(workoutSession) }
    }

    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didReceiveDataFromRemoteWorkoutSession data: [Data]) {
        let messages = data.compactMap(WatchLink.decode)
        Task { @MainActor in self.received(messages, from: workoutSession) }
    }
}

extension WatchWorkoutLink: WCSessionDelegate {
    /// WatchConnectivity delivers a live reply even when the HealthKit mirror
    /// is not delivering screens. It cannot pause a workout or insert samples.
    nonisolated func session(_ session: WCSession, didReceiveMessageData data: Data,
                             replyHandler: @escaping (Data) -> Void) {
        let snapshot = screens.withLock { $0 }
        let reply = WatchLink.screenReply(to: data, latest: snapshot.latest, ended: snapshot.ended,
                                          idle: snapshot.idle, now: .now)
        replyHandler(reply ?? Data())
    }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState,
                             error: (any Error)?) {
        let installed = Self.watchAppInstalled(session)
        Task { @MainActor in
            self.watchAppInstalled = installed
            if installed { self.applyWatchPolicy(.shared) }
        }
    }

    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        let installed = Self.watchAppInstalled(session)
        Task { @MainActor in
            self.watchAppInstalled = installed
            if installed { self.applyWatchPolicy(.shared) }
        }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) { }

    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        // Switching to another paired watch: activate again for the new one.
        session.activate()
    }
}
