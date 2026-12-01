import Foundation
import HealthKit

enum HealthField: String, CaseIterable, Identifiable, Codable {
    case height, weight, waist, restingHR, vo2
    var id: String { rawValue }
    var title: String {
        switch self {
        case .height: "Height"
        case .weight: "Weight"
        case .waist: "Waist"
        case .restingHR: "Resting heart rate"
        case .vo2: "VO₂max"
        }
    }
    var type: HKQuantityType {
        switch self {
        case .height: HKQuantityType(.height)
        case .weight: HKQuantityType(.bodyMass)
        case .waist: HKQuantityType(.waistCircumference)
        case .restingHR: HKQuantityType(.restingHeartRate)
        case .vo2: HKQuantityType(.vo2Max)
        }
    }
    var unit: HKUnit {
        switch self {
        case .height, .waist: .meterUnit(with: .centi)
        case .weight: .gramUnit(with: .kilo)
        case .restingHR: .count().unitDivided(by: .minute())
        case .vo2: HKUnit(from: "ml/kg*min")
        }
    }
    var maximumAge: Double {
        switch self {
        case .height: 5 * 365 * 86_400
        case .weight, .waist: 90 * 86_400
        case .restingHR: 7 * 86_400
        case .vo2: 365 * 86_400
        }
    }
    var validRange: ClosedRange<Double> {
        switch self {
        case .height: 100...250
        case .weight: 30...350
        case .waist: 45...205
        case .restingHR: 30...200
        case .vo2: 10...100
        }
    }
}

struct HealthReading: Codable, Equatable {
    var id: UUID
    var value: Double
    var date: Date
    var source: String
    func formatted(_ field: HealthField, units: RunUnits) -> String {
        switch field {
        case .height: units.height(value)
        case .weight: units.weight(value)
        case .waist: String(format: "%.1f in", value / 2.54)
        case .restingHR: String(format: "%.0f bpm", value)
        case .vo2: String(format: "%.1f ml/kg/min", value)
        }
    }
}

struct HealthSnapshot: Codable, Equatable {
    var refreshedAt: Date
    var readings: [String: HealthReading]
    func reading(_ field: HealthField) -> HealthReading? {
        guard let reading = readings[field.rawValue], reading.date <= .now,
              Date.now.timeIntervalSince(reading.date) <= field.maximumAge else { return nil }
        return reading
    }
}

extension EleRunStore {
    func usesHealth(_ field: HealthField) -> Bool {
        preferences.healthRequested == true && (preferences.healthPreferredFields ?? []).contains(field.rawValue)
    }
    func healthReading(_ field: HealthField) -> HealthReading? {
        guard usesHealth(field) else { return nil }
        return state.healthSnapshot?.reading(field)
    }
    var resolvedProfile: RunnerProfile {
        var value = state.profile
        if let h = healthReading(.height) { value.heightCM = h.value }
        if let w = healthReading(.weight) { value.weightKG = w.value }
        if let w = healthReading(.waist) { value.waistInches = w.value / 2.54 }
        if let r = healthReading(.restingHR) { value.restingHR = Int(r.value.rounded()) }
        return value
    }
    func setHealthPreference(_ field: HealthField, enabled: Bool) {
        let wasEnabled = usesHealth(field)
        var preferences = preferences
        var fields = Set(preferences.healthPreferredFields ?? [])
        if enabled { fields.insert(field.rawValue) } else { fields.remove(field.rawValue) }
        preferences.healthPreferredFields = Array(fields)
        var next = state
        next.preferences = preferences
        if field == .vo2, enabled, !wasEnabled, let reading = state.healthSnapshot?.reading(.vo2) {
            var journey = next.fitnessJourney ?? FitnessJourney()
            let result = FitnessResult(id: reading.id, date: reading.date, vo2max: reading.value, source: "Apple Health · \(reading.source)")
            // Opting in starts/restarts the Health baseline without a celebration.
            journey.rememberHealth(result)
            journey.celebratedAge = min(journey.celebratedAge ?? 75, FitnessScience.cardioAge(vo2max: reading.value, sex: profile.referenceSex))
            journey.referenceSex = profile.referenceSex
            next.fitnessJourney = journey
        }
        _ = commit(next)
    }
    func saveHealthSnapshot(_ snapshot: HealthSnapshot?) {
        var next = state
        next.healthSnapshot = snapshot
        if usesHealth(.vo2), state.fitnessResults.isEmpty, let reading = snapshot?.reading(.vo2) {
            let result = FitnessResult(id: reading.id, date: reading.date, vo2max: reading.value, source: "Apple Health · \(reading.source)")
            var journey = next.fitnessJourney ?? FitnessJourney()
            journey.consider(result, previous: fitnessResults, profile: profile, isDemo: state.isDemo)
            journey.rememberHealth(result)
            next.fitnessJourney = journey
        }
        _ = commit(next)
    }
}
