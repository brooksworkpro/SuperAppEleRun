import Foundation
import SwiftUI

enum RunUnits: String, Codable, CaseIterable, Identifiable {
    case imperial = "Miles, lb", metric = "Kilometers, kg"
    var id: String { rawValue }
    var title: String { self == .imperial ? "Imperial" : "Metric" }
    var summary: String { self == .imperial ? "Miles, feet, pounds, inches" : "Kilometers, meters, kilograms, centimeters" }
    var distanceSymbol: String { self == .imperial ? "mi" : "km" }
    var splitName: String { self == .imperial ? "Mile" : "Kilometer" }
    var metersPerDistance: Double { self == .imperial ? 1609.344 : 1000 }
    var weightScale: Double { self == .imperial ? 1 / 0.45359237 : 1 }
    var waistScale: Double { self == .imperial ? 1 : 2.54 }
    var elevationScale: Double { self == .imperial ? 1 / 0.3048 : 1 }
    /// What the region uses, by the same rule as the watch.
    static func regional(_ locale: Locale = .current) -> RunUnits {
        locale.measurementSystem == .us ? .imperial : .metric
    }
    func distanceValue(_ km: Double) -> Double { km * 1000 / metersPerDistance }
    func distance(_ km: Double) -> String {
        let value = distanceValue(km)
        if value > 0 && value < 1 { return "<1 " + distanceSymbol }
        return String(format: "%.0f %@", value, distanceSymbol)
    }
    func completedDistance(_ km: Double?) -> String {
        guard let km, km.isFinite, km >= 0 else { return "—" }
        func label(_ value: Double, symbol: String) -> String {
            let number = value > 0 && value < 0.1
                ? "<" + 0.1.formatted(.number.precision(.fractionLength(1)))
                : value.formatted(.number.precision(.fractionLength(1)))
            return "\(number) \(symbol)"
        }
        let miles = label(RunUnits.imperial.distanceValue(km), symbol: "mi")
        let kilometers = label(km, symbol: "km")
        return self == .imperial ? "\(miles) (\(kilometers))" : "\(kilometers) (\(miles))"
    }
    func milestoneDistance(_ km: Double) -> String { distance(km) }
    func courseDistance(_ km: Double) -> String {
        // Use smaller units, not rounded miles/km, for accurately measured courses.
        self == .metric ? String(format: "%.0f m", km * 1000) : String(format: "%.0f ft", km * 1000 / 0.3048)
    }
    func weight(_ kg: Double) -> String {
        String(format: "%.0f %@", kg * weightScale, self == .imperial ? "lb" : "kg")
    }
    func waist(_ inches: Double) -> String {
        let half = (inches * waistScale * 2).rounded() / 2
        return half.formatted(.number.precision(.fractionLength(0...1))) + " " + (self == .imperial ? "in" : "cm")
    }
    func pace(seconds: Double, kilometers: Double) -> String {
        guard kilometers.isFinite, kilometers > 0, seconds.isFinite, seconds > 0 else { return "—" }
        let pace = seconds / distanceValue(kilometers)
        guard pace.isFinite, pace < Double(Int.max) else { return "—" }
        return WorkoutRecord.clock(pace.rounded()) + " min/" + distanceSymbol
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
    var mountainID: String?
    private var expeditionRoute: String?
    var expeditionMeasure: ExpeditionMeasure? {
        get { expeditionRoute.flatMap(ExpeditionMeasure.init(rawValue:)) }
        set { expeditionRoute = newValue?.rawValue }
    }
    var expeditionGoal: Int?
    var expeditionLamp: Int? // GPS light from earlier journals.
    var timeLamp: Int?
    func lamp(for measure: ExpeditionMeasure) -> Int? { measure == .time ? timeLamp : expeditionLamp }
    var planPaused = false
    var workoutOptions: WorkoutOptions?
    var startingStage: Int? // Decode old selections; no longer used as a progression level.
    var preferredWorkout: WorkoutKind?
    var healthRequested: Bool?
    var healthPreferredFields: [String]?
    var hapticsEnabled: Bool? // Missing in older journals means on.
    var tipAskShown: Bool? // Optional for older journals and backups; only true suppresses the ask.
    /// How long the person could jog when they set it; missing in older journals (see JogLevel).
    var startingJog: StartingJog?
    /// The cardio age the person chose to aim for; missing means their real age (CardioGoals).
    var cardioGoal: Int?
    /// Answers to the short health questions before the first interval session; missing
    /// until answered. A concern stops interval sessions.
    var intervalScreening: IntervalScreening?
    /// Hides the heart rate target in interval efforts; missing means off.
    var medicationAffectsHeartRate: Bool?

    /// Before anything is saved: setup and the sample start in the region's units. A profile
    /// from before units were saved keeps miles and pounds.
    static func unsaved(isNew: Bool, locale: Locale = .current) -> RunnerPreferences {
        var preferences = RunnerPreferences()
        if isNew { preferences.units = .regional(locale) }
        return preferences
    }
}

extension WorkoutKind {
    /// Normalize legacy names only for display, without rewriting saved titles.
    static func displayName(_ name: String) -> String {
        switch name.lowercased() {
        case "walk–run", "walk and jog", "walk & jog": walkRun.rawValue
        case "easy walk": walk.rawValue
        default: name
        }
    }
}

extension EleRunStore {
    var preferences: RunnerPreferences { state.preferences ?? .unsaved(isNew: state.isDemo) }
    var runDays: [Int] { profile.runDays ?? [2, 4, 6] }
    var sessionMinutes: Int { profile.sessionMinutes ?? 20 }
    var preferredWorkout: WorkoutKind {
        preferences.preferredWorkout ?? .walkRun
    }
    var todaysKind: WorkoutKind { state.activeSession?.kind ?? preferredWorkout }
    var latestRestingHR: Int {
        state.checkIns.max(by: { $0.date < $1.date })?.restingHR ?? profile.restingHR
    }
    var bloodPressure: String {
        if let systolic = profile.systolic, let diastolic = profile.diastolic { return "\(systolic)/\(diastolic)" }
        if let check = state.checkIns.filter({ $0.systolic != nil && $0.diastolic != nil }).max(by: { $0.date < $1.date }),
           let systolic = check.systolic, let diastolic = check.diastolic { return "\(systolic)/\(diastolic)" }
        return "—"
    }
    var levelName: String { levelJourney.name }
    var tierName: String { tierJourney.tier.name }
}

struct IntervalStrip: View {
    let kind: WorkoutKind
    var minutes = 20
    var body: some View {
        IntervalBar(phases: kind.phases(minutes: minutes), height: 12)
            .accessibilityLabel(kind == .walkRun ? "Warm-up, alternating jog and walk intervals, cool-down" : "Warm-up, easy walk, cool-down")
    }
}
