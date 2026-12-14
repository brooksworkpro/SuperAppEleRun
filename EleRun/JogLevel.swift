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

    /// Length of each jog in the starting pattern; Couch to 5K walks go between them
    /// (TrainingEngine.walkBreak). Nil means one continuous easy jog. Not yet is week 1 of the
    /// NHS Couch to 5K.
    var jogLength: Double? {
        switch self {
        case .notYet: 60
        case .oneToTwoMinutes: 90
        case .fiveMinutes: 300
        case .tenMinutes: 600
        case .twentyMinutes: nil
        }
    }

    /// Most jogging in the first session, however long the session is: the matching NHS
    /// Couch to 5K session. Not yet is week 1 (8 × 1 min), 1–2 minutes week 2 (6 × 90 s),
    /// About 5 minutes week 5 run 1 (3 × 5 min), About 10 minutes week 6 run 2 (2 × 10 min),
    /// and 20 minutes or more week 5 run 3 (one 20-minute jog). Walking fills the rest.
    var startingJogLimit: Double {
        switch self {
        case .notYet: 480
        case .oneToTwoMinutes: 540
        case .fiveMinutes: 900
        case .tenMinutes, .twentyMinutes: 1200
        }
    }

    /// How the starting session reads in settings, such as "up to eight 1-minute jogs and
    /// 90-second walks".
    var patternSummary: String {
        switch self {
        case .notYet: "up to eight 1-minute jogs and 90-second walks"
        case .oneToTwoMinutes: "up to six 90-second jogs and 2-minute walks"
        case .fiveMinutes: "up to three 5-minute jogs and 3-minute walks"
        case .tenMinutes: "up to two 10-minute jogs and a 3-minute walk"
        case .twentyMinutes: "one easy jog of up to 20 minutes"
        }
    }
}

/// Optional, so older journals and backups decode unchanged: without it, Walk & jog keeps
/// building on the latest saved plan. Setting it starts Walk & jog again at that level.
struct StartingJog: Codable, Equatable {
    var level: JogLevel
    var setAt: Date
}
