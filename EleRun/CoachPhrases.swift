import Foundation

/// The two original prerecorded EleRun coaches, not installed system speech voices.
enum CoachVoice: String, Codable, CaseIterable, Identifiable {
    case sarah, james
    var id: String { rawValue }
    var name: String { self == .sarah ? "Sarah" : "James" }
    var gender: String { self == .sarah ? "Female" : "Male" }
    var blurb: String {
        self == .sarah ? "Warm and reassuring. Keeps it calm." : "Easygoing and upbeat. Keeps it light."
    }
}

/// Context keys for offline original-voice recordings, including the expanded
/// manifest. No system speech or claims of measured improvement.
enum CoachCue: String {
    case warmup, startEasy = "start_easy", jog, jogAgain = "jog_again"
    case walk, walkEarned = "walk_earned", cooldown, done, paused, resumed
    case easyReminder = "easy_reminder", almost
    case autoPaused = "auto_paused", autoResumed = "auto_resumed", sample
    case formPosture = "form_posture", formBreath = "form_breath"
    case formStrides = "form_strides", formArms = "form_arms", formLook = "form_look"
    case encourage1 = "encourage_1", encourage4 = "encourage_4", encourage5 = "encourage_5"
    case encourage6 = "encourage_6", encourage7 = "encourage_7", encourage8 = "encourage_8"
    case encourage9 = "encourage_9", encourage10 = "encourage_10", encourage11 = "encourage_11"
    case encourage12 = "encourage_12", encourage13 = "encourage_13"
    case encourage15 = "encourage_15", encourage16 = "encourage_16"
    case comeback, effortHigh = "effort_high", halfway, hill, hydrate
    case indoorStart = "indoor_start", oneMinute = "one_minute", talkTest = "talk_test"
    case general, walkEncouragement = "walk_encouragement", jogEncouragement = "jog_encouragement"
    case warmupEncouragement = "warmup_encouragement", cooldownEncouragement = "cooldown_encouragement"

    var recordingNames: [String] {
        CoachRecordingLibrary.recordingNames(for: self) + originalRecordingNames
    }

    private var originalRecordingNames: [String] {
        let count: Int
        switch self {
        case .general, .walkEncouragement, .jogEncouragement, .warmupEncouragement, .cooldownEncouragement:
            return []
        case .jog: count = 4
        case .warmup, .startEasy, .jogAgain, .walk, .walkEarned, .cooldown, .paused, .resumed,
             .halfway, .oneMinute, .talkTest:
            count = 3
        case .done:
            // The fourth original clip claims immediate heart improvement; don't use it.
            count = 3
        case .almost, .autoResumed, .comeback, .effortHigh, .hill, .hydrate: count = 2
        default: count = 1
        }
        return (1...count).map { $0 == 1 ? rawValue : "\(rawValue)_\($0)" }
    }
}

enum CoachPhrases {
    static let encouragement: [CoachCue] = [
        .general, .encourage1, .encourage4, .encourage5, .encourage6, .encourage7,
        .encourage8, .encourage9, .encourage10, .encourage11, .encourage12,
        .encourage13, .encourage15, .encourage16, .formPosture, .formBreath,
        .formStrides, .formArms, .formLook, .easyReminder, .talkTest, .effortHigh, .hydrate
    ]

    static func encouragement(phase: String, mode: RecordingMode, uphill: Bool) -> [CoachCue] {
        if uphill && mode == .outdoor { return [.hill, .talkTest, .effortHigh, .easyReminder, .general] }
        if phase == "Warm up" || phase == "Cool down" {
            let context: CoachCue = phase == "Warm up" ? .warmupEncouragement : .cooldownEncouragement
            return [context, .general, .formPosture, .formBreath, .formArms, .formLook, .talkTest,
                    .encourage1, .encourage5, .encourage6, .encourage13]
        }
        let context: CoachCue = phase == "Easy jog" ? .jogEncouragement : .walkEncouragement
        return [context] + encouragement.filter { mode == .outdoor || $0 != .encourage9 }
    }
}
