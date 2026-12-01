import Foundation
import SwiftUI

enum RunUnits: String, Codable, CaseIterable, Identifiable {
    case imperial = "Miles, lb", metric = "Kilometers, kg"
    var id: String { rawValue }
    func distance(_ km: Double) -> String {
        String(format: "%.2f %@", self == .imperial ? km / 1.609344 : km, self == .imperial ? "mi" : "km")
    }
    func weight(_ kg: Double) -> String {
        String(format: "%.0f %@", self == .imperial ? kg * 2.2046226 : kg, self == .imperial ? "lb" : "kg")
    }
    func height(_ cm: Double) -> String {
        if self == .metric { return String(format: "%.0f cm", cm) }
        let inches = Int((cm / 2.54).rounded())
        return "\(inches / 12)′ \(inches % 12)″"
    }
    func elevation(_ m: Double) -> String {
        String(format: "%.0f %@", self == .imperial ? m * 3.28084 : m, self == .imperial ? "ft" : "m")
    }
}

struct RunnerPreferences: Codable, Equatable {
    var units: RunUnits = .imperial
    var runnerColor = "Stone"
    var headwear = "Sweatband"
    var eyewear = "Nothing"
    var appTheme = "Ember"
    var planPaused = false
}

extension EleRunStore {
    var preferences: RunnerPreferences { state.preferences ?? RunnerPreferences() }
    var runDays: [Int] { profile.runDays ?? [2, 4, 6] }
    var sessionMinutes: Int { profile.sessionMinutes ?? 20 }
    var todaysKind: WorkoutKind { needsEasyDay ? .walk : .walkRun }
    var latestRestingHR: Int {
        state.checkIns.max(by: { $0.date < $1.date })?.restingHR ?? profile.restingHR
    }
    var bloodPressure: String {
        if let systolic = profile.systolic, let diastolic = profile.diastolic { return "\(systolic)/\(diastolic)" }
        if let check = state.checkIns.filter({ $0.systolic != nil && $0.diastolic != nil }).max(by: { $0.date < $1.date }),
           let systolic = check.systolic, let diastolic = check.diastolic { return "\(systolic)/\(diastolic)" }
        return "—"
    }
    var levelName: String {
        switch level {
        case 1: "First Spark"
        case 2...4: "Warming Up"
        case 5...9: "Finding Your Stride"
        case 10...14: "Endurance Mode"
        case 15...19: "Second Wind"
        case 20...24: "Heart of Oak"
        case 25...29: "Lionheart"
        default: "Legend"
        }
    }
    var tierName: String {
        switch level {
        case 1...4: "Spark"
        case 5...9: "Ember"
        case 10...14: "Pulse"
        case 15...19: "Tide"
        default: "Summit"
        }
    }
}

struct IntervalStrip: View {
    let kind: WorkoutKind
    var minutes = 20
    var body: some View {
        GeometryReader { geometry in
            let phases = kind.phases(minutes: minutes)
            let total = Double(minutes * 60)
            let gaps = Double(max(0, phases.count - 1)) * 3
            HStack(spacing: 3) {
                ForEach(phases) { phase in
                    Capsule().fill(phase.title == "Easy jog" ? RunStyle.orange : Color.primary.opacity(0.28))
                        .frame(width: max(1, (geometry.size.width - gaps) * phase.seconds / total))
                }
            }
        }.frame(height: 10).accessibilityLabel(kind == .walkRun ? "Warm-up, alternating jog and walk intervals, cool-down" : "Warm-up, easy walk, cool-down")
    }
}
