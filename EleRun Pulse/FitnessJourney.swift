import Foundation

struct FitnessMilestone: Codable, Equatable, Identifiable {
    let id: UUID
    let previousAge: Double
    let currentAge: Double
    let actualAge: Int
    let reachedOwnAge: Bool
    let source: String
    let date: Date
}

// Separate from activity rewards: a workout never fabricates a fitness result.
struct FitnessJourney: Codable, Equatable {
    var healthResults: [FitnessResult] = []
    var referenceSex: ReferenceSex?
    var celebratedAge: Double?
    var reachedOwnAge = false
    var pending: FitnessMilestone?

    mutating func rememberHealth(_ result: FitnessResult) {
        if let index = healthResults.firstIndex(where: { $0.id == result.id }) {
            healthResults[index] = result
        } else { healthResults.append(result) }
        healthResults.sort { $0.date < $1.date }
    }

    mutating func consider(_ result: FitnessResult, previous: [FitnessResult], profile: RunnerProfile, isDemo: Bool) {
        guard !isDemo, result.vo2max.isFinite, result.date <= .now else { return }
        let estimate: (FitnessResult) -> Double = {
            FitnessScience.cardioAge(vo2max: $0.vo2max, sex: profile.referenceSex)
        }
        let oldResults = previous.sorted { $0.date < $1.date }
        let current = estimate(result)
        if referenceSex != profile.referenceSex || celebratedAge == nil {
            referenceSex = profile.referenceSex
            celebratedAge = oldResults.map(estimate).min() ?? current
            if (26...74).contains(profile.age), (celebratedAge ?? 75) <= Double(profile.age) {
                reachedOwnAge = true
            }
        }
        guard !oldResults.contains(where: { $0.id == result.id }),
              let last = oldResults.last, result.date > last.date else { return }
        let old = estimate(last)
        // A source switch establishes a new baseline, not an improvement award.
        guard last.source == result.source else {
            celebratedAge = min(celebratedAge ?? current, current)
            return
        }
        let canCompareAge = (26...74).contains(profile.age)
        let crossed = canCompareAge && old > Double(profile.age) && current <= Double(profile.age) && !reachedOwnAge
        let improvedBest = current < (celebratedAge ?? old) - 0.5
        guard current < old, improvedBest || crossed else { return }
        celebratedAge = min(celebratedAge ?? current, current)
        if crossed { reachedOwnAge = true }
        pending = FitnessMilestone(id: result.id, previousAge: old, currentAge: current,
            actualAge: profile.age, reachedOwnAge: crossed, source: result.source, date: result.date)
    }
}

struct FitnessProgress {
    let firstAge: Double?
    let currentAge: Double?
    let actualAge: Int
    let count: Int
    let isDemo: Bool

    init(results: [FitnessResult], profile: RunnerProfile, isDemo: Bool) {
        let sorted = results.sorted { $0.date < $1.date }
        firstAge = sorted.first.map { FitnessScience.cardioAge(vo2max: $0.vo2max, sex: profile.referenceSex) }
        currentAge = sorted.last.map { FitnessScience.cardioAge(vo2max: $0.vo2max, sex: profile.referenceSex) }
        actualAge = profile.age
        count = sorted.count
        self.isDemo = isDemo
    }
    var canCompareAge: Bool { (26...74).contains(actualAge) }
    var atOwnAge: Bool { canCompareAge && currentAge.map { $0 <= Double(actualAge) } == true }
    var improved: Bool {
        guard count > 1, let firstAge, let currentAge else { return false }
        return currentAge < firstAge - 0.05
    }
    var fraction: Double {
        guard canCompareAge, let firstAge, let currentAge else { return 0 }
        if atOwnAge { return 1 }
        guard count > 1, firstAge > Double(actualAge) else { return 0 }
        return min(1, max(0, (firstAge - currentAge) / (firstAge - Double(actualAge))))
    }
    var title: String {
        if isDemo { return "Sample fitness journey" }
        guard currentAge != nil else { return "Your starting point is yours to set" }
        if atOwnAge { return "At or below your age" }
        if improved { return "Your reference estimate is moving lower" }
        return count > 1 ? "Your fitness story, over time" : "Your baseline is saved"
    }
    var detail: String {
        guard let firstAge, let currentAge else { return "Add an existing VO₂max result to start your comparison." }
        if count < 2 { return "A later result will show change. Workouts alone never change this estimate." }
        let bounded = firstAge <= 25 || firstAge >= 75 || currentAge <= 25 || currentAge >= 75
        let change = firstAge - currentAge
        let trend = bounded ? "First \(FitnessScience.ageLabel(firstAge)) → latest \(FitnessScience.ageLabel(currentAge))." : String(format: "%.1f reference years %@ than your first result.", abs(change), change >= 0 ? "lower" : "higher")
        return trend + (canCompareAge && firstAge > Double(actualAge) ? " Ring: progress from your first result toward your age." : " Compare results taken with the same method; estimates can vary.")
    }
}

extension EleRunStore {
    var fitnessProgress: FitnessProgress { FitnessProgress(results: fitnessResults, profile: profile, isDemo: state.isDemo) }

    func acknowledgeFitnessMilestone(_ id: UUID) {
        guard state.fitnessJourney?.pending?.id == id else { return }
        var next = state
        next.fitnessJourney?.pending = nil
        _ = commit(next)
    }
}
