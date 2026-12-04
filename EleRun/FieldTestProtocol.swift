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
    func title(units: RunUnits) -> String { title }
    var method: String {
        switch self {
        case .rockport: "Rockport · Kline 1987"
        case .byuJog: "BYU · George 1993"
        case .cooper: "Cooper 1968"
        }
    }
    // Retain the original source for existing measured-course results.
    var sourceKey: String { "\(method) · guided test v1" }
    var gpsSourceKey: String { "\(method) · GPS test v2" }
    var symbol: String {
        switch self {
        case .rockport: "figure.walk"
        case .byuJog: "figure.run"
        case .cooper: "stopwatch"
        }
    }
    var usesPulseInEquation: Bool { self != .cooper }
    var researchURL: URL {
        switch self {
        case .rockport: ResearchSources.rockport
        case .byuJog: ResearchSources.byuJog
        case .cooper: ResearchSources.cooper
        }
    }
    func eligibilityIssue(sex: ReferenceSex) -> String? {
        guard self == .cooper, sex != .male else { return nil }
        return "This equation is limited to the male reference group."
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

    var usesGPS: Bool { version == 2 }
    var sourceKey: String { usesGPS ? kind.gpsSourceKey : kind.sourceKey }

    func validationIssue(units: RunUnits) -> String? {
        validationIssue?.replacingOccurrences(of: "about 1,754 m",
            with: "about \(units.courseDistance(1.09 * 1.609344))")
    }

    var validationIssue: String? {
        guard version == 1 || version == 2 else { return "This test version is not supported. No result saved." }
        let sex: ReferenceSex = maleStudyGroup ? .male : .female
        if let issue = kind.eligibilityIssue(sex: sex) { return issue }
        guard elapsedSeconds.isFinite, elapsedSeconds > 0,
              measuredMeters.isFinite, measuredMeters > 0,
              weightKG.isFinite, (25...300).contains(weightKG) else {
            return "Check the test time, distance and profile weight."
        }
        if usesGPS {
            guard let gpsMeters, gpsMeters.isFinite, gpsMeters > 0,
                  abs(gpsMeters - measuredMeters) < 0.01 else {
                return "The GPS measurement is incomplete. No result saved."
            }
        }
        if kind.usesPulseInEquation || usesGPS {
            guard let finishPulse, (40...220).contains(finishPulse) else {
                return "Enter your heart rate at the finish (40–220 bpm)."
            }
        }
        if kind.usesPulseInEquation {
            guard abs(measuredMeters - 1609.344) < 0.01 else { return "This protocol requires exactly one mile." }
            if kind == .byuJog {
                let minimum = maleStudyGroup ? 480.0 : 540.0
                guard elapsedSeconds >= minimum, let finishPulse, finishPulse <= 180 else {
                    return "Outside this equation’s limits: ≥\(maleStudyGroup ? "8" : "9") minutes and finish pulse ≤180 bpm. No estimate saved. Don’t change pace to qualify."
                }
            }
        } else {
            guard abs(elapsedSeconds - 720) < 0.01 else { return "The Cooper test requires a full, uninterrupted 12 minutes." }
            guard measuredMeters / 1609.344 >= 1.09 else {
                return "No reliable estimate below about 1,754 m. Your current estimate is unchanged."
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
