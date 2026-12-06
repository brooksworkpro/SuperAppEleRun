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
    func accepts(_ reading: HealthReading, at date: Date = .now) -> Bool {
        reading.value.isFinite && validRange.contains(reading.value)
            && reading.date <= date && date.timeIntervalSince(reading.date) <= maximumAge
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
        case .waist: units.waist(value / 2.54)
        case .restingHR: String(format: "%.0f bpm", value)
        case .vo2: String(format: "%.0f ml/kg/min", value)
        }
    }
    var fitnessResult: FitnessResult {
        FitnessResult(id: id, date: date, vo2max: value, source: "Apple Health · \(source)")
    }
}

/// Health characteristics have no sample timestamp or quantity unit.
struct HealthBirthDate: Codable, Equatable {
    static let preferenceKey = "dateOfBirth"
    var year: Int
    var month: Int
    var day: Int

    var date: Date? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let components = DateComponents(year: year, month: month, day: day)
        guard let date = calendar.date(from: components) else { return nil }
        let actual = calendar.dateComponents([.year, .month, .day], from: date)
        guard actual.year == year, actual.month == month, actual.day == day else { return nil }
        return date
    }
    func age(at now: Date = .now) -> Int? {
        guard let date, date <= now else { return nil }
        return RunnerProfile.completedYears(since: date, at: now)
    }
}

struct HealthSnapshot: Codable, Equatable {
    var refreshedAt: Date
    var readings: [String: HealthReading]
    var vo2Readings: [HealthReading]?
    var dateOfBirth: HealthBirthDate?
    func reading(_ field: HealthField) -> HealthReading? {
        guard let reading = readings[field.rawValue], field.accepts(reading) else { return nil }
        return reading
    }
}

extension EleRunStore {
    func usesHealth(_ field: HealthField) -> Bool {
        preferences.healthRequested == true && (preferences.healthPreferredFields ?? []).contains(field.rawValue)
    }
    var usesHealthDateOfBirth: Bool {
        preferences.healthRequested == true
            && (preferences.healthPreferredFields ?? []).contains(HealthBirthDate.preferenceKey)
    }
    var healthBirthDate: HealthBirthDate? {
        guard usesHealthDateOfBirth, let birthDate = state.healthSnapshot?.dateOfBirth,
              birthDate.age(at: currentDate) != nil else { return nil }
        return birthDate
    }
    func setHealthDateOfBirthPreference(enabled: Bool) {
        var preferences = preferences
        var fields = Set(preferences.healthPreferredFields ?? [])
        if enabled { fields.insert(HealthBirthDate.preferenceKey) }
        else { fields.remove(HealthBirthDate.preferenceKey) }
        preferences.healthPreferredFields = Array(fields)
        setPreferences(preferences)
    }
    func healthReading(_ field: HealthField) -> HealthReading? {
        guard usesHealth(field) else { return nil }
        return state.healthSnapshot?.reading(field)
    }
    var healthFitnessResults: [FitnessResult] {
        guard usesHealth(.vo2), let snapshot = state.healthSnapshot,
              let latest = snapshot.reading(.vo2) else { return [] }
        if let readings = snapshot.vo2Readings {
            return readings.filter { HealthField.vo2.accepts($0) }.map(\.fitnessResult)
        }
        // Journals from before full Health history was fetched keep observed samples.
        var results = (state.fitnessJourney?.healthResults ?? []).filter {
            $0.date <= .now && Date.now.timeIntervalSince($0.date) <= HealthField.vo2.maximumAge
                && $0.vo2max.isFinite && HealthField.vo2.validRange.contains($0.vo2max)
                && $0.id != latest.id
        }
        results.append(latest.fitnessResult)
        return results
    }
    var resolvedProfile: RunnerProfile {
        let now = currentDate
        var value = state.profile
        value.age = healthBirthDate?.age(at: now) ?? value.currentAge(at: now)
        // This is a current-age snapshot, not a second copy of the manual anchor.
        value.ageSetAt = now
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
            let result = reading.fitnessResult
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
        if usesHealth(.vo2), let reading = snapshot?.reading(.vo2) {
            let result = reading.fitnessResult
            var journey = next.fitnessJourney ?? FitnessJourney()
            // Compare the former newest reading, regardless of where it was saved.
            // FitnessJourney itself still forbids a celebration on a source switch.
            var comparisonProfile = profile
            if let age = snapshot?.dateOfBirth?.age(at: currentDate), usesHealthDateOfBirth {
                comparisonProfile.age = age
            }
            journey.consider(result, previous: fitnessResults, profile: comparisonProfile, isDemo: state.isDemo)
            for sample in snapshot?.vo2Readings ?? [reading] where HealthField.vo2.accepts(sample) {
                journey.rememberHealth(sample.fitnessResult)
            }
            next.fitnessJourney = journey
        }
        _ = commit(next)
    }
}
