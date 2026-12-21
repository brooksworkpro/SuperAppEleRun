import Foundation

/// A one-use workout, prepared on iPhone from the plan the runner reviewed.
/// The original TrainingPlan is opaque to the Watch and returns unchanged.
struct OfflinePlan: Codable, Sendable {
    struct Step: Codable, Equatable, Sendable {
        let title: String
        let seconds: Double
        let style: WatchLink.Style
    }

    let id: UUID
    let owner: UUID?
    let created: Date
    let title: String
    let steps: [Step]
    let original: Data
    let outdoor: Bool
    let walking: Bool
    let autoPause: Bool
    let haptics: Bool
    let imperial: Bool
    let priorGain: Double
    let volume: Double
    var clips: [String: Data]

    var quickStart: Bool { original.isEmpty }
    var duration: Double { steps.reduce(0) { $0 + $1.seconds } }
    func isUsable(at now: Date) -> Bool {
        (0...86_400).contains(now.timeIntervalSince(created)) &&
        !steps.isEmpty && steps.count <= 500 && duration <= 86_400 &&
        steps.allSatisfy { $0.seconds.isFinite && $0.seconds > 0 && $0.style != .done } &&
        priorGain.isFinite && priorGain >= 0 && (0...1).contains(volume) && (!quickStart || (steps.count == 1 && (walking ? steps[0].style == .walk : steps[0].style == .jog)))
    }

    func phase(at elapsed: Double) -> (index: Int, left: Double)? {
        guard elapsed.isFinite, elapsed >= 0 else { return nil }
        var end = 0.0
        for (i, step) in steps.enumerated() {
            end += step.seconds
            if elapsed < end { return (i, end - elapsed) }
        }
        return nil
    }
}

/// The clock is independent of GPS, connection state and how often the UI updates.
struct OfflineClock: Codable, Sendable {
    let started: Date
    private(set) var breaks: [Break] = []
    struct Break: Codable, Sendable {
        let start: Date
        let automatic: Bool
        var end: Date?
    }
    var current: Break? { breaks.last.flatMap { $0.end == nil ? $0 : nil } }
    mutating func pause(at date: Date, automatic: Bool) {
        if let current {
            if !automatic, current.automatic, date >= current.start {
                breaks[breaks.count - 1] = Break(start: current.start, automatic: false)
            }
            return
        }
        guard date >= (breaks.last?.end ?? started) else { return }
        breaks.append(Break(start: date, automatic: automatic))
    }
    mutating func resume(at date: Date) {
        guard let current, date >= current.start else { return }
        breaks[breaks.count - 1].end = date
    }
    func elapsed(at date: Date) -> Double {
        let paused = breaks.reduce(0.0) { $0 + max(0, min(date, $1.end ?? date).timeIntervalSince($1.start)) }
        return max(0, date.timeIntervalSince(started) - paused)
    }
    func valid(through end: Date) -> Bool {
        var cursor = started
        for item in breaks {
            guard item.start >= cursor, let resumed = item.end, resumed >= item.start, resumed <= end else { return false }
            cursor = resumed
        }
        return cursor <= end
    }
}

/// Hysteresis keeps one noisy fix from pausing or resuming a workout.
struct WristMotion {
    enum Action { case pause, resume }
    private var since: Date?
    private var last: Date?
    mutating func observe(speed: Double?, at date: Date, clock: OfflineClock) -> Action? {
        defer { last = date }
        if let last, !(0...4).contains(date.timeIntervalSince(last)) { since = nil }
        guard let speed, speed.isFinite, speed >= 0 else { since = nil; return nil }
        let paused = clock.current
        guard paused?.automatic != false, paused == nil ? speed < 0.4 : speed >= 1.0 else {
            since = nil
            return nil
        }
        if since == nil { since = date }
        guard let since, date.timeIntervalSince(since) >= (paused == nil ? 15 : 3) else { return nil }
        self.since = nil
        return paused == nil ? .pause : .resume
    }
}

/// Plans and policy arrive in separate WatchConnectivity callbacks, in either
/// order. Hold a newer file until the matching permission arrives. Only the
/// iPhone's own timestamps are compared when cancelling an older transfer.
extension OfflinePlan {
    func cancelled(through cutoff: Date?) -> Bool {
        guard let cutoff else { return false }
        return !quickStart && created <= cutoff
    }

    func allowed(expectedID: String?, pairedOwner: UUID?, consumed: String?) -> Bool {
        if quickStart { return owner == nil || owner == pairedOwner }
        return owner != nil && owner == pairedOwner && expectedID == id.uuidString && consumed != expectedID
    }

    enum ImportAction { case save, confirmSaved, acknowledge, reject }

    /// A retried delivery can arrive while the phone is saving, after its
    /// acknowledgement was lost, or after a user deleted an accepted workout.
    func importAction(pairedOwner: UUID?, accepted: Bool, existing: Bool, sameStart: Bool) -> ImportAction {
        guard let owner, owner == pairedOwner else { return .reject }
        if accepted { return .acknowledge }
        if existing { return sameStart ? .confirmSaved : .reject }
        return .save
    }
}
