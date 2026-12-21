import Foundation

/// Prerecorded EleRun coaches, not installed system speech voices.
/// Keep existing raw values stable for saved choices and playback history.
enum CoachVoice: String, Codable, CaseIterable, Identifiable {
    case sarah, james, pedro, pedroSpanish = "pedro_es"
    case olivia, oliviaSpanish = "olivia_es", roger, alice

    var id: String { rawValue }
    var name: String {
        switch self {
        case .sarah: "Sarah"
        case .james: "James"
        case .pedro, .pedroSpanish: "Pedro"
        case .olivia, .oliviaSpanish: "Olivia"
        case .roger: "Roger"
        case .alice: "Alice"
        }
    }
    var gender: String {
        switch self {
        case .james, .pedro, .pedroSpanish, .roger: "Male"
        default: "Female"
        }
    }
    var language: String {
        switch self {
        case .pedroSpanish, .oliviaSpanish: "Spanish"
        default: "English"
        }
    }
    var blurb: String {
        switch self {
        case .sarah: "Warm and reassuring. Keeps it calm."
        case .james: "Easygoing and upbeat. Keeps it light."
        case .pedro, .pedroSpanish: "Warm and relaxed. Latin American accent."
        case .olivia, .oliviaSpanish: "Clear and friendly. Latin American accent."
        case .roger: "Laid-back and steady. American accent."
        case .alice: "Clear and engaging. British accent."
        }
    }
}

/// Context keys for offline original-voice recordings, including the expanded
/// manifest. No system speech or claims of measured improvement.
enum CoachCue: String, CaseIterable {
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

/// Choose only original recordings. No inference about form or breathing
/// from the runner's speed or heart rate.
enum CoachFocus: String, CaseIterable, Codable, Sendable {
    case adaptive, form, breathing, variety
    var title: String { rawValue.capitalized }
    var detail: String {
        switch self {
        case .adaptive: "Adjusts tips to your recent sessions, plan, terrain and current interval."
        case .form: "Posture, relaxed arms and stride reminders."
        case .breathing: "Breathing and conversational pace reminders."
        case .variety: "A mix of tips and encouragement."
        }
    }

    func cues(for phase: WorkoutPhase, adjustment: TrainingAdjustment?, mode: RecordingMode,
              uphill: Bool, recovering: Bool) -> [CoachCue] {
        guard !phase.isHard else { return [] }
        if phase.resolvedKind == .warmUp { return [.warmupEncouragement, .formPosture, .formArms] }
        if phase.resolvedKind == .coolDown { return [.cooldownEncouragement, .formBreath] }
        let easy: [CoachCue] = [.formBreath, .talkTest, .easyReminder]
        let form: [CoachCue] = phase.resolvedKind == .jog
            ? [.formPosture, .formArms, .formStrides, .formLook] : [.formPosture, .formArms, .formLook]
        switch self {
        case .breathing: return easy
        case .form: return form
        case .variety: return CoachPhrases.encouragement(phase: phase.title, mode: mode, uphill: uphill)
        case .adaptive:
            if recovering { return [.formBreath, .easyReminder] }
            if uphill && mode == .outdoor { return [.hill] }
            switch adjustment {
            case .returning, .recoveryWalk, .easier, .symptoms: return easy
            case .increase: return phase.resolvedKind == .jog ? form : easy
            default: return phase.resolvedKind == .jog ? [.jogEncouragement] + form : [.walkEncouragement] + easy
            }
        }
    }
}
