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
