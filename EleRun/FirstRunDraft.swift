import SwiftUI
import Observation

/// Draft-only answers. Nothing replaces the samples until the final setup action.
@MainActor @Observable
final class FirstRunDraft {
    var profile = RunnerProfile.fresh
    var referenceSex: ReferenceSex?
    var habits = ExerciseHabits()
    var healthFilled: [HealthField: Double] = [:]
    var bodyHealthMessage: String?
    var heartHealthMessage: String?
    var readingHealth = false

    var aboutValid: Bool {
        !profile.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && (1...120).contains(profile.age) && referenceSex != nil
    }

    func fillHealth(_ fields: [HealthField], store: EleRunStore) async {
        guard !readingHealth else { return }
        readingHealth = true
        defer { readingHealth = false }
        if store.preferences.healthRequested != true {
            await store.health.connect(journal: store)
        } else {
            await store.health.refresh(journal: store, force: true)
        }
        var missing: [String] = []
        for field in fields {
            guard let reading = store.state.healthSnapshot?.reading(field),
                  let value = Self.editableValue(reading, field: field) else {
                missing.append(field.title.lowercased())
                continue
            }
            switch field {
            case .height: profile.heightCM = value
            case .weight: profile.weightKG = value
            case .waist: profile.waistInches = value
            case .restingHR: profile.restingHR = Int(value)
            case .vo2: continue
            }
            healthFilled[field] = value
        }
        if fields == [.restingHR] {
            heartHealthMessage = missing.isEmpty ? "Filled from Apple Health." : "No resting heart rate in Apple Health yet."
        } else if missing.count == fields.count {
            bodyHealthMessage = "Apple Health didn’t share these. Enter them below."
        } else {
            bodyHealthMessage = missing.isEmpty ? "Filled from Apple Health." : "No \(missing.joined(separator: ", ")) in Apple Health. Enter it below."
        }
    }

    private static func editableValue(_ reading: HealthReading, field: HealthField) -> Double? {
        let value = field == .waist ? reading.value / 2.54 : field == .restingHR ? reading.value.rounded() : reading.value
        let range: ClosedRange<Double>
        switch field {
        case .height: range = 100...230
        case .weight: range = 30...350
        case .waist: range = 18...80
        case .restingHR: range = 35...130
        case .vo2: return nil
        }
        return range.contains(value) ? value : nil
    }

    func save(to store: EleRunStore) -> Bool {
        // A restored or real journal must never enter the destructive sample-save path.
        guard store.state.isDemo, store.state.activeSession == nil,
              aboutValid, habits.index != nil, let referenceSex else { return false }
        var result = profile
        result.name = result.name.trimmingCharacters(in: .whitespacesAndNewlines)
        result.referenceSex = referenceSex
        result.ageSetAt = .now
        result.exerciseHabits = habits
        result.homeElevationM = 0
        result.runDays = [2, 4, 6]
        result.sessionMinutes = habits.frequency == .lessThanWeekly ? 20 : 30
        let kind: WorkoutKind = habits.frequency == .lessThanWeekly ? .walk : .walkRun
        guard result.hasBasicInfo,
              store.saveProfile(result, startFresh: true, ageWasEdited: true, startingWorkout: kind) else { return false }
        let values: [HealthField: Double] = [.height: result.heightCM, .weight: result.weightKG,
            .waist: result.waistInches, .restingHR: Double(result.restingHR)]
        for field in [HealthField.height, .weight, .waist, .restingHR] {
            let current = store.state.healthSnapshot?.reading(field).flatMap { Self.editableValue($0, field: field) }
            let matches = healthFilled[field] == values[field] && current == values[field] && current != nil
            store.setHealthPreference(field, enabled: matches)
        }
        return true
    }
}

/// Root-owned presentation action, shared by the sample banners in every tab.
@MainActor @Observable
final class FirstRunPresentation {
    enum Entry: String, Identifiable { case welcome, about; var id: String { rawValue } }
    var entry: Entry?
    func present(_ entry: Entry, store: EleRunStore) {
        guard store.state.isDemo, store.state.activeSession == nil, store.errorMessage == nil else { return }
        self.entry = entry
    }
}
