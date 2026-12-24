import ActivityKit
import Foundation

struct WorkoutActivityAttributes: ActivityAttributes, Sendable {
    struct ContentState: Codable, Hashable, Sendable {
        var phase: String
        var paused: Bool
        var autoPaused: Bool
        var elapsed: Double
        var clockStart: Date
        var clockEnd: Date
        var distance: String

        /// The paused clock, written the way the running one counts: 0:22, then 1:05:00.
        var pausedClock: String {
            let seconds = max(0, Int(elapsed))
            return seconds >= 3600
                ? String(format: "%d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
                : String(format: "%d:%02d", seconds / 60, seconds % 60)
        }
    }
    var sessionID: String
    var title: String
}
