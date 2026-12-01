import Foundation

// HUNT waist model: Nes et al. 2011. Coefficients reproduced in
// Peterman et al. 2020, JAHA, Table 1 (PMC7428991).
// Activity coding follows DeLannoy & Ross 2020, MSSE, Table 1:
// frequency × intensity × duration, 0–45; not the separate 0–15 HUNT index.
enum ExerciseFrequency: String, Codable, CaseIterable, Identifiable {
    case lessThanWeekly, weekly, twoOrThree, almostDaily
    var id: String { rawValue }
    var title: String {
        switch self {
        case .lessThanWeekly: "Never / less than once a week"
        case .weekly: "Once a week"
        case .twoOrThree: "2–3 times a week"
        case .almostDaily: "Almost every day"
        }
    }
    var score: Double {
        switch self { case .lessThanWeekly: 0; case .weekly: 1; case .twoOrThree: 2; case .almostDaily: 3 }
    }
}

enum ExerciseIntensity: String, Codable, CaseIterable, Identifiable {
    case easy, breathingHard, nearExhaustion
    var id: String { rawValue }
    var title: String {
        switch self {
        case .easy: "Easy, without heavy breathing"
        case .breathingHard: "Heavy breathing and sweating"
        case .nearExhaustion: "Near exhaustion"
        }
    }
    var score: Double {
        switch self { case .easy: 0; case .breathingHard: 5; case .nearExhaustion: 10 }
    }
}

enum ExerciseDuration: String, Codable, CaseIterable, Identifiable {
    case under30, atLeast30
    var id: String { rawValue }
    var title: String { self == .under30 ? "Under 30 minutes" : "30 minutes or more" }
    var score: Double { self == .under30 ? 1 : 1.5 }
}

struct ExerciseHabits: Codable, Equatable {
    var frequency: ExerciseFrequency?
    var intensity: ExerciseIntensity?
    var duration: ExerciseDuration?

    var index: Double? {
        guard let frequency else { return nil }
        if frequency == .lessThanWeekly { return 0 }
        guard let intensity, let duration else { return nil }
        return frequency.score * intensity.score * duration.score
    }
}

enum ProfileFitnessEstimate {
    static func vo2peak(_ profile: RunnerProfile) -> Double? {
        guard (20...90).contains(profile.age),
              profile.waistInches.isFinite, (18...80).contains(profile.waistInches),
              (35...130).contains(profile.restingHR),
              let activity = profile.exerciseHabits?.index else { return nil }
        let age = Double(profile.age)
        let waist = profile.waistInches * 2.54
        let pulse = Double(profile.restingHR)
        let value: Double
        if profile.referenceSex == .male {
            value = 100.27 - 0.296 * age - 0.369 * waist - 0.155 * pulse + 0.226 * activity
        } else {
            value = 74.736 - 0.247 * age - 0.259 * waist - 0.114 * pulse + 0.198 * activity
        }
        // This is a display guard, not the study's validation range. Never clamp
        // an implausible prediction into a plausible-looking personal result.
        guard value.isFinite, (10...90).contains(value) else { return nil }
        return value
    }

    static func unavailableReason(_ profile: RunnerProfile) -> String {
        if !(20...90).contains(profile.age) {
            return "The profile estimate is for ages 20–90, the age range studied in HUNT. You can still use EleRun and optionally add an existing fitness result."
        }
        if profile.exerciseHabits?.index == nil {
            return "Answer the exercise questions in Profile to calculate your estimate. You do not need a VO₂max test result."
        }
        return "Check your waist measurement and resting pulse. These entries do not give a usable estimate; EleRun will not replace it with a made-up number."
    }
}

extension EleRunStore {
    var profileVO2Estimate: Double? { ProfileFitnessEstimate.vo2peak(profile) }
    var currentVO2: Double? { fitnessResults.last?.vo2max ?? profileVO2Estimate }
    var isProfileEstimate: Bool { fitnessResults.isEmpty && profileVO2Estimate != nil }
    var fitnessSourceLabel: String {
        fitnessResults.last?.source ?? (isProfileEstimate ? "Profile estimate · HUNT" : "Complete your profile")
    }
    var fitnessEstimateCaption: String {
        if isProfileEstimate { return "Estimated from your profile" }
        return fitnessResults.isEmpty ? "Finish your profile for an estimate" : "Estimated from a fitness result"
    }
}
