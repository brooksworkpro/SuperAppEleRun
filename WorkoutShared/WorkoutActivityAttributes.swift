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
    }
    var sessionID: String
    var title: String
}
