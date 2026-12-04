import Foundation

/// Each equation is tied to its own protocol and study population, not ordinary workouts.
enum FieldTestKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case rockport, byuJog, cooper
    var id: String { rawValue }
    var title: String {
        switch self {
        case .rockport: "One-mile walk"
        case .byuJog: "One-mile jog"
        case .cooper: "12-minute run / walk"
        }
    }
    func title(units: RunUnits) -> String {
        guard needsPulse else { return title }
        return "One-mile \(self == .rockport ? "walk" : "jog")"
    }
    func courseDistance(units: RunUnits) -> String {
        "one measured mile (1,760 yd)"
    }
    func instructions(units: RunUnits) -> [String] {
        guard needsPulse else { return instructions }
        var steps = instructions
        let distance = "one mile (1,760 yd / 5,280 ft)"
        steps[0] = "Use a flat outdoor course measured to exactly \(distance). Four 400 m laps are short of a mile. Use the marked endpoint, not GPS. No treadmills."
        if self == .rockport {
            steps[2] = "Walk briskly for the whole course. No jogging or running. Start and tap Finish course at measured markers. No pauses."
        } else {
            steps[2] = "Jog steadily for the whole course. No walking breaks or sprinting. Start and finish at measured markers."
        }
        return steps
    }
    var method: String {
        switch self {
        case .rockport: "Rockport · Kline 1987"
        case .byuJog: "BYU · George 1993"
        case .cooper: "Cooper 1968"
        }
    }
    var sourceKey: String { "\(method) · guided test v1" }
    var symbol: String {
        switch self {
        case .rockport: "figure.walk"
        case .byuJog: "figure.run"
        case .cooper: "stopwatch"
        }
    }
    var needsPulse: Bool { self != .cooper }
    var subtitle: String {
        switch self {
        case .rockport: "Brisk walk · finish pulse required"
        case .byuJog: "Steady, non-maximal jog · finish pulse required"
        case .cooper: "Hard-effort distance test · regular runners only"
        }
    }
    var population: String {
        switch self {
        case .rockport: "Studied in healthy men and women aged 30–69."
        case .byuJog: "Studied in relatively fit men and women aged 18–29."
        case .cooper: "Male reference group. EleRun supports ages 18–52."
        }
    }
    var instructions: [String] {
        switch self {
        case .rockport:
            ["Use a flat, measured outdoor mile (1,760 yd). Four 400 m laps are short. No treadmills.",
             "Walk gently for at least five minutes. Prepare to measure your finish pulse.",
             "Walk briskly for the full mile. No jogging or running. Start and finish at marked endpoints; no pauses.",
             "Measure pulse immediately: use a monitor or 10-second count. Do not use resting pulse.",
             "Cool down walking if you feel well."]
        case .byuJog:
            ["Use a flat, measured outdoor mile (1,760 yd). Four 400 m laps are short. No treadmills.",
             "Warm up for five minutes. Only test if you already jog comfortably. Prepare to measure your finish pulse.",
             "Jog steadily; no walking breaks or sprinting. Start and finish at measured markers.",
             "Study limits: men ≥8 min; women ≥9 min; finish pulse ≤180 bpm. These are equation limits, not safe targets. Don’t force your pace.",
             "Measure pulse immediately: a monitor or 10-second count. Cool down walking if well."]
        case .cooper:
            ["Use a flat, measured outdoor course in mild conditions. Have a helper track timing and distance.",
             "Warm up for at least five minutes. Strenuous test for healthy, regular runners; not beginners.",
             "Cover as much distance as safely possible in 12 minutes. Keep an even pace. Walk as needed; stop for warning symptoms.",
             "Use course markings. Your helper records your exact position at 12:00. Enter distance afterward; GPS is only a reference.",
             "Cool down walking for 5–10 minutes if well. Don’t repeat a hard test in the same session."]
        }
    }
    var researchURL: URL {
        switch self {
        case .rockport: ResearchSources.rockport
        case .byuJog: ResearchSources.byuJog
        case .cooper: ResearchSources.cooper
        }
    }
    var equation: String {
        switch self {
        case .rockport: "132.853 − 0.0769 × weight (lb) − 0.3877 × age + 6.315 × male study group (1 or 0) − 3.2649 × time (decimal minutes) − 0.1565 × finish pulse (bpm)."
        case .byuJog: "100.5 + 8.344 × male study group (1 or 0) − 0.1636 × weight (kg) − 1.438 × time (decimal minutes) − 0.1928 × finish pulse (bpm)."
        case .cooper: "(Distance in miles − 0.3138) ÷ 0.0278."
        }
    }
    func eligibilityIssue(age: Int, sex: ReferenceSex) -> String? {
        switch self {
        case .rockport:
            return (30...69).contains(age) ? nil : "This test covers ages 30–69. Keep your profile estimate instead."
        case .byuJog:
            return (18...29).contains(age) ? nil : "This test covers ages 18–29. Choose another test or your profile estimate."
        case .cooper:
            return (18...52).contains(age) && sex == .male ? nil : "This equation is limited to the male reference group, ages 18–52."
        }
    }
}

struct FieldTestPerformance: Codable, Equatable, Sendable {
    var kind: FieldTestKind
    var version: Int = 1
    var age: Int
    var maleStudyGroup: Bool
    var weightKG: Double
    var elapsedSeconds: Double
    var measuredMeters: Double
    var finishPulse: Int?
    var pulseMethod: String?
    var gpsMeters: Double?

    func validationIssue(units: RunUnits) -> String? {
        validationIssue?.replacingOccurrences(of: "about 1,754 m",
            with: "about \(units.courseDistance(1.09 * 1.609344))")
            .replacingOccurrences(of: "exactly one measured mile", with: "exactly \(kind.courseDistance(units: units))")
    }

    var validationIssue: String? {
        let sex: ReferenceSex = maleStudyGroup ? .male : .female
        if let issue = kind.eligibilityIssue(age: age, sex: sex) { return issue }
        guard elapsedSeconds.isFinite, elapsedSeconds > 0,
              measuredMeters.isFinite, measuredMeters > 0,
              weightKG.isFinite, (25...300).contains(weightKG) else {
            return "Check the test time, measured distance and profile weight."
        }
        if kind.needsPulse {
            guard abs(measuredMeters - 1609.344) < 0.01 else { return "This protocol requires exactly one measured mile." }
            guard let finishPulse, (40...220).contains(finishPulse) else {
                return "Enter your immediate finish pulse (40–220 bpm). Entry limits aren’t exercise targets."
            }
            if kind == .byuJog {
                let minimum = maleStudyGroup ? 480.0 : 540.0
                guard elapsedSeconds >= minimum, finishPulse <= 180 else {
                    return "Outside this equation’s limits: ≥\(maleStudyGroup ? "8" : "9") minutes and finish pulse ≤180 bpm. No estimate saved. Don’t change pace to qualify."
                }
            }
        } else {
            guard abs(elapsedSeconds - 720) < 0.01 else { return "The Cooper test requires a full, uninterrupted 12 minutes." }
            guard measuredMeters / 1609.344 >= 1.09 else {
                return "No reliable estimate below about 1,754 m. Keep your profile estimate; don’t push for a score."
            }
        }
        guard let value = rawEstimate, value.isFinite, (10...90).contains(value) else {
            return "Outside the display range (10–90 mL/kg/min). Check your inputs; no result saved."
        }
        return nil
    }
    private var rawEstimate: Double? {
        let minutes = elapsedSeconds / 60
        let male = maleStudyGroup ? 1.0 : 0.0
        switch kind {
        case .rockport:
            guard let finishPulse else { return nil }
            return 132.853 - 0.0769 * weightKG * 2.2046226218 - 0.3877 * Double(age)
                + 6.315 * male - 3.2649 * minutes - 0.1565 * Double(finishPulse)
        case .byuJog:
            guard let finishPulse else { return nil }
            return 100.5 + 8.344 * male - 0.1636 * weightKG - 1.438 * minutes - 0.1928 * Double(finishPulse)
        case .cooper:
            return (measuredMeters / 1609.344 - 0.3138) / 0.0278
        }
    }
    var estimate: Double? { validationIssue == nil ? rawEstimate : nil }
    var timeLabel: String {
        let seconds = Int(elapsedSeconds.rounded())
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}
