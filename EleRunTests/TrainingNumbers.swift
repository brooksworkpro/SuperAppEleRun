import Testing
@testable import EleRun

/// The training numbers, written out apart from the engine. The simulations compare plans with
/// these, so changing a number in the app fails the tests instead of moving both together.
enum TrainingNumbers {
    /// No more than 10% above the most jogging in one finished session in 30 days (Frandsen 2025).
    static let sessionCeiling = 1.10
    static let capWindowDays = 30
    /// No single jog over 1.5 times the longest recent one (a practical app rule).
    static let longestJogCeiling = 1.5
    static let minimumWalkBreak = 60.0
    static let maximumBlocks = 8
    static let progressionRules = 2
}

@Suite("Training numbers")
struct TrainingNumbersTests {
    @Test func appUsesTheWrittenNumbers() {
        #expect(TrainingEngine.sessionCeiling == TrainingNumbers.sessionCeiling)
        #expect(TrainingHistory.capWindowDays == TrainingNumbers.capWindowDays)
        #expect(TrainingEngine.longestJogCeiling == TrainingNumbers.longestJogCeiling)
        #expect(TrainingEngine.minimumWalkBreak == TrainingNumbers.minimumWalkBreak)
        #expect(TrainingEngine.maximumBlocks == TrainingNumbers.maximumBlocks)
        #expect(TrainingEngine.progressionRules == TrainingNumbers.progressionRules)
        #expect(TrainingEngine.volumeHoldRatio == 1.10)
        #expect(TrainingEngine.stepBackShare == 0.90)
        #expect(TrainingHistory.completionShare == 0.85)
        #expect(TrainingHistory.breakDays == 7)
        #expect(TrainingHistory.typeBreakDays == 14)
        #expect(TrainingHistory.sessionsPerStep == 2)
        #expect(FitnessChecks.checkWeeks == 5)
        #expect(FitnessChecks.recheckWeeks == 2)
        #expect(CardioPlanner.baseSeconds == 20 * 60)
        #expect(CardioPlanner.sessionsAtBase == 2)
        #expect(CardioPlanner.effortSeconds == 4 * 60)
        #expect(CardioPlanner.shortEffortSeconds == 3 * 60)
        #expect(CardioPlanner.recoverySeconds == 3 * 60)
        #expect(CardioPlanner.maximumEfforts == 4)
        #expect(CardioPlanner.minimumEfforts == 2)
    }
}
