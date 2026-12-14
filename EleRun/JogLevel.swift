import Foundation

/// The answer to "Right now, how long can you jog without stopping?". It sets where
/// Walk & jog starts. Cardio age never sets it: heart fitness doesn't show whether legs are
/// used to running.
enum JogLevel: String, Codable, CaseIterable, Identifiable {
    case notYet, oneToTwoMinutes, fiveMinutes, tenMinutes, twentyMinutes
    var id: String { rawValue }

    var title: String {
        switch self {
        case .notYet: "Not yet"
        case .oneToTwoMinutes: "1–2 minutes"
        case .fiveMinutes: "About 5 minutes"
        case .tenMinutes: "About 10 minutes"
        case .twentyMinutes: "20 minutes or more"
        }
    }

    /// Jog and walk block lengths of the starting pattern, repeated to fit the session.
    /// Nil means one continuous easy jog. Not yet is week 1 of the NHS Couch to 5K.
    var pattern: (jog: Double, walk: Double)? {
        switch self {
        case .notYet: (60, 90)
        case .oneToTwoMinutes: (90, 120)
        case .fiveMinutes: (300, 120)
        case .tenMinutes: (600, 120)
        case .twentyMinutes: nil
        }
    }

    /// How the starting pattern reads in settings, such as "1-minute jogs, 90-second walks".
    var patternSummary: String {
        switch self {
        case .notYet: "1-minute jogs with 90-second walks"
        case .oneToTwoMinutes: "90-second jogs with 2-minute walks"
        case .fiveMinutes: "5-minute jogs with 2-minute walks"
        case .tenMinutes: "10-minute jogs with 2-minute walks"
        case .twentyMinutes: "one continuous easy jog"
        }
    }
}

/// Optional, so older journals and backups decode unchanged: without it, Walk & jog keeps
/// building on the latest saved plan. Setting it starts Walk & jog again at that level.
struct StartingJog: Codable, Equatable {
    var level: JogLevel
    var setAt: Date
}
