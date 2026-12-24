import Foundation

/// Messages between the iPhone and the Apple Watch during a mirrored workout session
/// (`HKWorkoutSession.sendToRemoteWorkoutSession`). The iPhone stays in charge of the plan,
/// timing, coaching and saving; the watch sends heart rate and pause requests and shows what
/// the iPhone tells it. JSON with a version: anything malformed or from another version is ignored.
enum WatchLink {
    static let version = 1
    /// The iPhone resends the status at least this often, so the watch's clocks stay in step.
    static let statusInterval: TimeInterval = 10
    /// The watch treats the iPhone as out of reach after this long without a status.
    static let silenceLimit: TimeInterval = 60
    /// A phase switch taps the wrist only when the previous status is this recent: a status that
    /// arrives after a reconnect doesn't tap for a switch that happened while disconnected.
    static let tapWindow: TimeInterval = 15
    /// Sent with the iPhone's other settings: how far the subscription reaches.
    static let subscribedUntil = "subscribedUntil"

    struct Reading: Codable, Equatable, Sendable {
        var date: Date
        var bpm: Double
    }

    enum Style: String, Codable, Equatable, Sendable {
        case warmUp, walk, jog, hard, coolDown, done
    }

    struct Target: Codable, Equatable, Sendable {
        var lower: Int
        var upper: Int
    }

    /// Optional for compatibility with earlier phones, watches and untimed checks.
    struct PlanProgress: Codable, Equatable, Sendable {
        let index: Int
        let count: Int
        let total: Double
        let next: String?

        func fraction(elapsed: Double) -> Double {
            guard total.isFinite, total > 0, elapsed.isFinite else { return 0 }
            return min(1, max(0, elapsed / total))
        }
    }

    /// What the watch shows, sent by the iPhone whenever it changes and every 10 seconds.
    struct Status: Codable, Equatable, Sendable {
        /// The iPhone's phase title, such as "Walk", "Jog" or "Hard effort".
        var phase: String
        var style: Style
        /// Changes at every phase switch.
        var phaseNumber: Int
        /// Time left in the phase when `sentAt`; nil when the phase has no countdown (one-mile checks).
        var phaseSecondsLeft: Double?
        /// Active seconds when `sentAt`.
        var elapsed: Double
        var paused: Bool
        var canPause: Bool
        /// The hard-effort heart rate range, only during hard efforts and only when it's shown on iPhone.
        var target: Target?
        /// The You › Haptics setting.
        var haptics: Bool
        var sentAt: Date
        var plan: PlanProgress? = nil
        var expedition: Expedition? = nil
        /// Random for each live phone link. Never a stored workout or user identifier.
        var linkID: UUID? = nil

        /// Time left in the phase and active time at `date`, counted on from `sentAt` unless paused.
        func secondsLeft(at date: Date) -> Double? {
            phaseSecondsLeft.map { max(0, $0 - running(until: date)) }
        }
        func elapsed(at date: Date) -> Double { elapsed + running(until: date) }
        private func running(until date: Date) -> Double {
            paused || style == .done ? 0 : max(0, date.timeIntervalSince(sentAt))
        }

        /// Ordinary elevation changes ride the same ten-second update as the clocks.
        /// Send a different summit, a pending flag or a lost estimate promptly.
        func showsSame(as other: Status) -> Bool {
            phase == other.phase && style == other.style && phaseNumber == other.phaseNumber
                && paused == other.paused && canPause == other.canPause && target == other.target
                && haptics == other.haptics && plan == other.plan
                && expedition?.summit == other.expedition?.summit
                && expedition?.imperial == other.expedition?.imperial
                && expedition?.state == other.expedition?.state
        }
    }

    enum Message: Codable, Equatable, Sendable {
        /// iPhone → watch.
        case status(Status)
        /// iPhone → watch: the workout or check ended on iPhone.
        case end
        /// Watch → iPhone: readings exactly as the watch measured them.
        case heartRate([Reading])
        /// Watch → iPhone: the person tapped Pause or Resume on the watch.
        case setPaused(Bool)
        /// A live request only. Older versions ignore this case.
        case requestStatus(UUID?)
    }

    /// A one-shot, read-only reply. No stored context, past workouts or sensor data. `idle` means no
    /// workout is open on iPhone: a watch still following an old link is told to stop.
    static func screenReply(to data: Data, latest: Status?, ended: UUID?, idle: Bool = false, now: Date) -> Data? {
        guard case .requestStatus(let requested)? = decode(data) else { return nil }
        if let requested, requested == ended || (idle && latest == nil) { return encode(.end) }
        guard let latest, let active = latest.linkID,
              requested == nil || requested == active,
              abs(now.timeIntervalSince(latest.sentAt)) <= 2 * statusInterval else { return nil }
        return encode(.status(latest))
    }

    /// A healthy mirror never polls. Allow the first screen four seconds, then
    /// request a fresh screen at most once per normal update interval.
    struct Screen: Equatable, Sendable {
        private(set) var status: Status?
        private(set) var receivedAt: Date?
        private(set) var usingBackup = false
        private(set) var requestedAt: Date?
        let startedAt: Date
        static let firstRequestDelay: TimeInterval = 4

        /// Sleep until the next possible refresh, even during a prolonged outage.
        func nextCheck(at now: Date) -> TimeInterval {
            let cooldown = requestedAt.map { statusInterval - now.timeIntervalSince($0) } ?? 0
            let silence = receivedAt.map { (usingBackup ? statusInterval : 2 * statusInterval) - now.timeIntervalSince($0) } ?? 0
            return max(1, cooldown, silence)
        }

        func isStale(at now: Date) -> Bool {
            guard let receivedAt, let status else { return true }
            return now.timeIntervalSince(receivedAt) >= 2 * statusInterval
                || now.timeIntervalSince(status.sentAt) >= 2 * statusInterval
        }

        func needsRefresh(at now: Date) -> Bool {
            guard let receivedAt else { return now.timeIntervalSince(startedAt) >= Self.firstRequestDelay }
            return isStale(at: now) || (usingBackup && now.timeIntervalSince(receivedAt) >= statusInterval)
        }

        func canRetry(at now: Date) -> Bool {
            requestedAt.map { now.timeIntervalSince($0) >= 3 } ?? true
        }

        func canControl(at now: Date) -> Bool {
            status?.canPause == true && !usingBackup && !needsRefresh(at: now)
        }

        func outOfReach(at now: Date) -> Bool {
            now.timeIntervalSince(receivedAt ?? startedAt) > silenceLimit
        }

        mutating func request(at now: Date, manual: Bool = false) -> Message? {
            guard needsRefresh(at: now), canRetry(at: now) else { return nil }
            if !manual, let requestedAt, now.timeIntervalSince(requestedAt) < statusInterval { return nil }
            requestedAt = now
            return .requestStatus(status?.linkID)
        }

        /// A delayed reply must never undo a pause, rewind a timer or retrigger a tap.
        mutating func accept(_ new: Status, backup: Bool, at now: Date) -> Tap? {
            guard abs(now.timeIntervalSince(new.sentAt)) <= 2 * statusInterval,
                  !backup || new.linkID != nil else { return nil }
            if let status {
                // The mirror carries one iPhone link at a time: a new one there means EleRun was
                // reopened. A backup reply must come from the link already on screen.
                guard status.linkID == new.linkID || !backup,
                      new.sentAt > status.sentAt ||
                        (usingBackup && !backup && new == status) else { return nil }
            }
            let tap = WatchLink.tap(from: status, to: new)
            status = new
            receivedAt = now
            usingBackup = backup
            return tap
        }
    }

    private struct Envelope: Codable {
        var version: Int
        var message: Message
    }

    static func encode(_ message: Message) -> Data? {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        return try? encoder.encode(Envelope(version: version, message: message))
    }

    static func decode(_ data: Data) -> Message? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        guard let envelope = try? decoder.decode(Envelope.self, from: data), envelope.version == version else { return nil }
        return envelope.message
    }

    /// WatchConnectivity answers on its own queue. A closure written inside main-actor code would
    /// close the app there, so the answer is read here and then taken to the main actor.
    static func answer(_ received: @escaping @MainActor @Sendable (Message) -> Void) -> @Sendable (Data) -> Void {
        { reply in
            guard let message = decode(reply) else { return }
            Task { @MainActor in received(message) }
        }
    }

    enum Tap: Equatable, Sendable {
        case none
        /// Every phase switch.
        case phase
        /// Stronger: a hard effort starts or ends.
        case hardEffort
    }

    /// The wrist tap for a new status, following the You › Haptics setting.
    static func tap(from old: Status?, to new: Status) -> Tap {
        guard new.haptics, let old, old.phaseNumber != new.phaseNumber,
              new.sentAt.timeIntervalSince(old.sentAt) <= tapWindow else { return .none }
        return (old.style == .hard) != (new.style == .hard) ? .hardEffort : .phase
    }
}
