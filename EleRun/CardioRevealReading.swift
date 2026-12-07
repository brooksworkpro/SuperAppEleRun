import Foundation

/// Display-only comparison. Never creates results, milestones, rewards or predictions.
struct CardioRevealReading {
    enum Kind { case goalZone, first, different, lower, steady, higher }
    let id: UUID
    let age: Double
    let actualAge: Int
    let previous: Double?
    let previousIsProfile: Bool
    let vo2: Double?
    let vo2Change: Double?
    let heading: String
    let lowerConfidence: Bool
    let kind: Kind

    init(result: FitnessResult?, milestone: FitnessMilestone?, history: [FitnessResult], profile: RunnerProfile,
         previousAge: Double?, previousWasProfile: Bool, referenceSex: ReferenceSex?) {
        let current = result ?? history.first { $0.id == milestone?.id }
        let date = current?.date ?? milestone?.date ?? .now
        let sex = referenceSex ?? profile.referenceSex
        let earlier = history.last { $0.id != current?.id && $0.date < date }
        let priorMeasured = earlier.map { FitnessScience.cardioAge(vo2max: $0.vo2max, sex: sex) }
        let fallback = ProfileFitnessEstimate.vo2peak(profile).map { FitnessScience.cardioAge(vo2max: $0, sex: sex) }
        id = current?.id ?? milestone!.id
        age = milestone?.currentAge ?? FitnessScience.cardioAge(vo2max: current!.vo2max, sex: sex)
        actualAge = milestone?.actualAge ?? profile.age
        previous = priorMeasured ?? milestone?.previousAge ?? previousAge ?? fallback
        previousIsProfile = milestone == nil && earlier == nil && (previousWasProfile || previousAge == nil && fallback != nil)
        vo2 = current?.vo2max
        let sameSource = earlier?.source == (current?.source ?? milestone?.source)
        vo2Change = sameSource ? current.flatMap { new in earlier.map { new.vo2max - $0.vo2max } } : nil
        lowerConfidence = current?.fieldTest?.lowerConfidence == true
        if result != nil, let test = current?.fieldTest?.kind {
            heading = "\(test.title) test complete"
        } else {
            heading = "\(current?.source ?? milestone!.source) result"
        }
        // Only measured, same-source readings can cross a goal or show an improvement.
        // A source switch is a baseline, as in FitnessJourney; a profile is not a measured result.
        if milestone?.reachedOwnAge == true || (sameSource && (previous ?? 0) > Double(actualAge) && age <= Double(actualAge)) {
            kind = .goalZone
        } else if earlier == nil && milestone == nil {
            kind = .first
        } else if !sameSource && milestone == nil {
            kind = .different
        } else if let previous, previous - age >= 0.5 {
            kind = .lower
        } else if let previous, age - previous >= 0.5 {
            kind = .higher
        } else {
            kind = .steady
        }
    }
    static func changeLabel(_ change: Double) -> String {
        let magnitude = abs(change) > 0 && abs(change) < 1 ? "<1" : abs(change).formatted(.number.precision(.fractionLength(0)))
        return (change > 0 ? "+" : change < 0 ? "−" : "") + magnitude
    }
    private var years: Int { max(1, Int(abs((previous ?? age) - age).rounded())) }
    var isPositive: Bool { kind == .goalZone || kind == .first || kind == .lower }
    var chip: String {
        switch kind {
        case .goalZone: "In your goal zone"
        case .first: "Your first measured number"
        case .different: "New baseline · different test"
        case .lower: "\(years) \(years == 1 ? "year" : "years") younger than your last check"
        case .steady: "About the same as your last check"
        case .higher: "\(years) \(years == 1 ? "year" : "years") higher than your last check"
        }
    }
    var detail: String {
        switch kind {
        case .goalZone: "Your cardio age is at or below your age."
        case .first: previousIsProfile && previous != nil ? "Replaces your profile estimate of \(FitnessScience.ageLabel(previous!))." : "Retest in 5 weeks to start your trend."
        case .different: "Compare future results using the same test."
        case .lower: "Your training is moving the number."
        case .steady: "Steady. Your trend matters more than one test."
        case .higher: "Results vary with sleep, heat and pacing. Your trend matters more than one test."
        }
    }
    var symbol: String {
        switch kind {
        case .goalZone: "sparkles"
        case .first: "checkmark.circle"
        case .different: "arrow.triangle.branch"
        case .lower: "arrow.down"
        case .steady: "equal"
        case .higher: "arrow.up"
        }
    }
}
