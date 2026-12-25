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
    /// The plan counts a change this small as about the same.
    let withinVariation: Bool
    let heading: String
    let lowerConfidence: Bool
    let kind: Kind

    init?(result: FitnessResult?, milestone: FitnessMilestone?, history: [FitnessResult], profile: RunnerProfile,
          previousAge: Double?, previousWasProfile: Bool, referenceSex: ReferenceSex?) {
        let current = result ?? history.first { $0.id == milestone?.id }
        let sex = referenceSex ?? profile.referenceSex
        guard let readingID = current?.id ?? milestone?.id,
              let readingAge = milestone?.currentAge ?? current.map({ FitnessScience.cardioAge(vo2max: $0.vo2max, sex: sex) }),
              let source = current?.source ?? milestone?.source else { return nil }
        let date = current?.date ?? milestone?.date ?? .now
        let earlier = history.last { $0.id != current?.id && $0.date < date }
        let priorMeasured = earlier.map { FitnessScience.cardioAge(vo2max: $0.vo2max, sex: sex) }
        let fallback = ProfileFitnessEstimate.vo2peak(profile).map { FitnessScience.cardioAge(vo2max: $0, sex: sex) }
        id = readingID
        age = readingAge
        actualAge = milestone?.actualAge ?? profile.age
        previous = priorMeasured ?? milestone?.previousAge ?? previousAge ?? fallback
        previousIsProfile = milestone == nil && earlier == nil && (previousWasProfile || previousAge == nil && fallback != nil)
        vo2 = current?.vo2max
        let sameSource = earlier?.source == (current?.source ?? milestone?.source)
        vo2Change = sameSource ? current.flatMap { new in earlier.map { new.vo2max - $0.vo2max } } : nil
        withinVariation = if let change = vo2Change, let test = current?.fieldTest?.kind {
            abs(change) < FitnessChecks.margin(test)
        } else { false }
        lowerConfidence = current?.fieldTest?.lowerConfidence == true
        if result != nil, let test = current?.fieldTest?.kind {
            heading = "\(test.title) test complete"
        } else {
            heading = "\(source) result"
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
        case .goalZone: return "Your cardio age is at or below your age."
        case .first:
            if previousIsProfile, let previous { return "Replaces your profile estimate of \(FitnessScience.ageLabel(previous))." }
            return "Retest in 5 weeks to start your trend."
        case .different: return "Compare future results using the same test."
        case .lower: return withinVariation ? "Within normal day-to-day variation for this check." : "Your training is moving the number."
        case .steady: return "Steady. Your trend matters more than one test."
        case .higher: return "Results vary with sleep, heat and pacing. Your trend matters more than one test."
        }
    }
    /// Over the number: “Was 57”, or “Estimate 57” when only the profile came before.
    var previousLine: String? {
        previous.map { "\(previousIsProfile ? "Estimate" : "Was") \(FitnessScience.ageLabel($0))" }
    }
}

enum SummitLight: Equatable, Sendable {
    case normal, sunrise, aurora

    /// A reopened result can only use the previous measurement at that point in history.
    static func current(_ history: [FitnessResult], profile: RunnerProfile, isDemo: Bool,
                        through id: UUID? = nil, actualAge: Int? = nil) -> Self {
        guard !isDemo, history.count >= 2 else { return .normal }
        let index = id.map { requested in history.lastIndex { $0.id == requested } ?? -1 } ?? history.count - 1
        guard index > 0 else { return .normal }
        let latest = history[index]
        let prior = history[index - 1]
        guard latest.isReliable, prior.isReliable, latest.id != prior.id, latest.date > prior.date,
              latest.source == prior.source, !latest.source.isEmpty,
              latest.fieldTest?.lowerConfidence != true, prior.fieldTest?.lowerConfidence != true else { return .normal }
        let previous = FitnessScience.cardioAge(vo2max: prior.vo2max, sex: profile.referenceSex)
        let current = FitnessScience.cardioAge(vo2max: latest.vo2max, sex: profile.referenceSex)
        let age = Double(actualAge ?? profile.currentAge(at: latest.date))
        if previous > age, current <= age { return .aurora }
        return previous - current >= 0.5 ? .sunrise : .normal
    }
}

extension EleRunStore {
    var summitLight: SummitLight {
        .current(fitnessResults, profile: profile, isDemo: state.isDemo)
    }
}
