import Foundation

/// Every recording has its own last-played date, separately for each coach/language.
/// Context pools rotate by least-recent use; general encouragement can stay quiet
/// rather than repeat something heard in the last seven days.
@MainActor
struct CoachPlaybackHistory {
    private let defaults: UserDefaults
    private let rotationWindow: TimeInterval = 7 * 24 * 60 * 60

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    func choose(from urls: [URL], coach: CoachVoice, required: Bool, now: Date = .now) -> URL? {
        let history = load(coach)
        let unheard = urls.filter { history[$0.lastPathComponent] == nil }
        if let next = unheard.randomElement() { return next }
        let rested = urls.filter { now.timeIntervalSince1970 - (history[$0.lastPathComponent] ?? 0) >= rotationWindow }
        if let next = rested.randomElement() { return next }
        guard required else { return nil }
        // A small mandatory context (e.g. pause) may be exhausted before a week.
        // Never suppress an essential timing cue; choose its oldest recording.
        return urls.min { (history[$0.lastPathComponent] ?? 0) < (history[$1.lastPathComponent] ?? 0) }
    }

    func played(_ url: URL, coach: CoachVoice, at date: Date = .now) {
        var history = load(coach)
        history[url.lastPathComponent] = date.timeIntervalSince1970
        defaults.set(history, forKey: key(coach))
    }

    private func key(_ coach: CoachVoice) -> String { "coach.playbackHistory.v2.\(coach.rawValue)" }

    private func load(_ coach: CoachVoice) -> [String: Double] {
        if let values = defaults.dictionary(forKey: key(coach)) {
            return values.compactMapValues { ($0 as? NSNumber)?.doubleValue }
        }
        // Retain the previous rotation history when upgrading. These old records
        // had no dates, so conservatively regard them as recently heard once.
        let old = defaults.stringArray(forKey: "coach.recentRecordings") ?? []
        let prefix = coach.rawValue + "_"
        var history: [String: Double] = [:]
        for (index, name) in old.enumerated() where name.hasPrefix(prefix) {
            history[name] = Date.now.timeIntervalSince1970 - Double(old.count - index)
        }
        defaults.set(history, forKey: key(coach))
        return history
    }
}
