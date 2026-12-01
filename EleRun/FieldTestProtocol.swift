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
        guard needsPulse, units == .metric else { return title }
        return "1.609344 km \(self == .rockport ? "walk" : "jog")"
    }
    func courseDistance(units: RunUnits) -> String {
        units == .imperial ? "one measured mile" : "1.609344 km (one measured mile)"
    }
    func instructions(units: RunUnits) -> [String] {
        guard needsPulse else { return instructions }
        var steps = instructions
        let distance = units == .imperial ? "one mile (5,280 ft)" : "1.609344 km (the one-mile protocol)"
        steps[0] = "Use a flat, accurately measured outdoor course of exactly \(distance). Four \(units.elevation(400)) track laps fall \(units.elevation(9.344)) short of this course. Do not use a treadmill."
        if self == .rockport {
            steps[2] = "Walk the entire measured course as briskly as you safely can without jogging or running. Start at the course marker and tap Finish course at the end marker. There is no pause."
        } else {
            steps[2] = "Jog steadily for the full measured course without walking breaks or sprinting. This is not a race. Start and finish the timer at the measured markers."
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
        case .cooper: "The original equation was studied in 115 male Air Force personnel aged 17–52. EleRun limits it to adults aged 18–52 in the male study group."
        }
    }
    var instructions: [String] {
        switch self {
        case .rockport:
            ["Use a flat, accurately measured outdoor mile (1,609.344 m). Four 400 m laps are 9.344 m short of a mile. Do not use a treadmill.",
             "Warm up with at least five minutes of easy walking. Know how you will measure your pulse before you start.",
             "Walk the entire mile as briskly as you safely can without jogging or running. Start at the course marker and tap Finish mile at the end marker. There is no pause.",
             "Measure your pulse immediately at the finish using a monitor, or count for 10 seconds and enter the count. Do not use your resting pulse.",
             "Cool down with easy walking if you feel well. The original study used repeated walks; a single app attempt is a less controlled estimate."]
        case .byuJog:
            ["Use a flat, accurately measured outdoor mile (1,609.344 m), not a treadmill. Four 400 m laps are not a full mile.",
             "Warm up for at least five minutes. This test is for people who already jog comfortably. Prepare to measure your finish pulse.",
             "Jog steadily for the full mile without walking breaks or sprinting. This is not a race. Start and finish the timer at the measured markers.",
             "The study required at least 8 minutes for men or 9 minutes for women, and a heart rate no higher than 180 bpm. These are equation limits, not safe heart-rate targets. Do not force your pace to get a score.",
             "Measure pulse immediately at the finish with a monitor or a 10-second count. Cool down with easy walking if you feel well."]
        case .cooper:
            ["Use a flat, accurately measured outdoor track or course in mild conditions. Arrange for someone to help with timing and distance if possible.",
             "Warm up for at least five minutes. This is a strenuous test for apparently healthy, regularly active runners—not a beginner workout.",
             "Cover as much distance as you safely can in exactly 12 minutes, aiming for an even pace. Walking is allowed when needed. Never continue through warning symptoms.",
             "Keep track of distance from course markings. At 12:00 the timer ends; note your exact finish position. Enter the measured distance afterward. GPS is only a reference.",
             "Cool down by walking slowly for 5–10 minutes if you feel well. Do not repeat a hard test in the same session to chase a higher number."]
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
        case .cooper: "(Distance in miles − 0.3138) ÷ 0.0278. This inverts the distance regression printed in Cooper’s 1968 paper; it is not a laboratory measurement."
        }
    }
    func eligibilityIssue(age: Int, sex: ReferenceSex) -> String? {
        switch self {
        case .rockport:
            return (30...69).contains(age) ? nil : "This walk equation was studied at ages 30–69. EleRun will not extend it to your profile’s age. Your profile estimate remains available."
        case .byuJog:
            return (18...29).contains(age) ? nil : "This jog equation was studied at ages 18–29. EleRun will not extend it to your profile’s age. Try a suitable walking test or keep the profile estimate."
        case .cooper:
            return (18...52).contains(age) && sex == .male ? nil : "EleRun uses the original Cooper equation only for adults aged 18–52 in the male study group. It does not assume the equation has equal accuracy for other groups."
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
        validationIssue?.replacingOccurrences(of: "1.09 miles (about 1,754 m)",
            with: units.courseDistance(1.09 * 1.609344))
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
                return "Enter the pulse measured immediately at the finish (40–220 bpm). This app entry range is not a safe exercise range."
            }
            if kind == .byuJog {
                let minimum = maleStudyGroup ? 480.0 : 540.0
                guard elapsedSeconds >= minimum, finishPulse <= 180 else {
                    return "The jog was outside the study’s limits: at least \(maleStudyGroup ? "8" : "9") minutes and a finish pulse no higher than 180 bpm. No estimate will be saved. Do not speed up or keep exercising to meet a number."
                }
            }
        } else {
            guard abs(elapsedSeconds - 720) < 0.01 else { return "The Cooper test requires a full, uninterrupted 12 minutes." }
            guard measuredMeters / 1609.344 >= 1.09 else {
                return "Cooper’s original paper marked the lowest distance estimates as unreliable. EleRun does not calculate below 1.09 miles (about 1,754 m). Keep your profile estimate; do not push harder to get a score."
            }
        }
        guard let value = rawEstimate, value.isFinite, (10...90).contains(value) else {
            return "The equation returned a value outside EleRun’s display range of 10–90 mL/kg/min. No fitness result will be created; check your measurements rather than treating this as a diagnosis."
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
