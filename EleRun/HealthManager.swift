import Foundation
import HealthKit
import Observation

@MainActor @Observable
final class HealthManager {
    let store = HKHealthStore()
    var busy = false
    var message: String?
    var accessFailure: HealthAccessFailure?
    var exportMessage: String?
    private var profileRefreshInProgress = false
    var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    private var readTypes: Set<HKObjectType> {
        Set(HealthField.allCases.map { $0.type as HKObjectType }
            + [HKQuantityType(.heartRate), HKCharacteristicType(.dateOfBirth)])
    }

    /// Called when the user enters a Health feature, never at cold app launch or for the sample,
    /// which uses no Health data.
    func prepare(journal: EleRunStore) async {
        guard isAvailable, !busy, !journal.state.isDemo, journal.preferences.healthRequested != false else { return }
        do {
            let status = try await store.statusForAuthorizationRequest(toShare: [], read: readTypes)
            if journal.preferences.healthRequested == nil || status == .shouldRequest {
                await connect(journal: journal)
            } else {
                adoptAutomaticFields(journal)
                await refresh(journal: journal)
            }
        } catch {
            accessFailure = HealthAccessFailure(error: error)
        }
    }

    private func adoptAutomaticFields(_ journal: EleRunStore) {
        // Setup choice is per phone. Later manual edits still opt a field out.
        let key = "healthAutomaticFields-v2"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        for field in HealthField.allCases { journal.setHealthPreference(field, enabled: true) }
        UserDefaults.standard.set(true, forKey: key)
    }

    func connect(journal: EleRunStore) async {
        guard isAvailable, !busy else { return }
        busy = true
        message = nil
        accessFailure = nil
        defer { busy = false }
        do {
            // Reading measurements must not depend on permission to save workouts.
            // Indoor coaching and reviewed exports request write access separately.
            try await store.requestAuthorization(toShare: [], read: readTypes)
            var preferences = journal.preferences
            preferences.healthRequested = true
            journal.setPreferences(preferences)
            await refresh(journal: journal)
            adoptAutomaticFields(journal)
        } catch {
            accessFailure = HealthAccessFailure(error: error)
            let systemError = error as NSError
            NSLog("EleRun Health authorization failed (%@ %ld): %@",
                  systemError.domain, systemError.code, systemError.localizedDescription)
        }
    }

    func refresh(journal: EleRunStore, force: Bool = false) async {
        guard isAvailable, !profileRefreshInProgress, journal.preferences.healthRequested == true else { return }
        let refreshKey = "healthLastSuccessfulProfileRefresh-v1"
        if !force, let lastRefresh = UserDefaults.standard.object(forKey: refreshKey) as? Date,
           Date.now.timeIntervalSince(lastRefresh) < 8 * 60 * 60 {
            return
        }
        profileRefreshInProgress = true
        defer { profileRefreshInProgress = false }
        do {
            var readings: [String: HealthReading] = [:]
            for field in HealthField.allCases where field != .vo2 {
                if let sample = try await latest(field.type, unit: field.unit, since: .now.addingTimeInterval(-field.maximumAge)),
                   field.accepts(sample) {
                    readings[field.rawValue] = sample
                }
            }
            let vo2Readings = try await recentVO2Readings()
            readings[HealthField.vo2.rawValue] = vo2Readings.last
            // A denied characteristic read returns no value; manual age stays available.
            let dateOfBirth = sharedDateOfBirth()
            guard journal.preferences.healthRequested == true else { return }
            let refreshedAt = Date.now
            journal.saveHealthSnapshot(HealthSnapshot(refreshedAt: refreshedAt, readings: readings,
                vo2Readings: vo2Readings, dateOfBirth: dateOfBirth))
            // Persist only successful reads, including an empty result; failures remain retryable.
            UserDefaults.standard.set(refreshedAt, forKey: refreshKey)
            message = readings.isEmpty && dateOfBirth == nil
                ? "No recent samples. Apple keeps read permissions private. Check Health → profile → Apps → EleRun."
                : "Readings refreshed. Selected fields use them; manual entries stay saved."
        } catch {
            // Do not continue showing old imported values as freshly authorized after a failed read.
            journal.saveHealthSnapshot(nil)
            message = "Health data is unavailable right now. Unlock your iPhone and try again. Your entered values are still available."
        }
    }

    func latest(_ type: HKQuantityType, unit: HKUnit, since start: Date) async throws -> HealthReading? {
        let now = Date.now
        let predicate = HKQuery.predicateForSamples(withStart: start, end: now, options: [.strictStartDate, .strictEndDate])
        let query = HKSampleQueryDescriptor(predicates: [.quantitySample(type: type, predicate: predicate)],
            sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)], limit: 1)
        guard let sample = try await query.result(for: store).first, sample.endDate <= now else { return nil }
        return HealthReading(id: sample.uuid, value: sample.quantity.doubleValue(for: unit), date: sample.endDate,
                             source: sample.sourceRevision.source.name)
    }

    private func recentVO2Readings() async throws -> [HealthReading] {
        let field = HealthField.vo2
        let now = Date.now
        let predicate = HKQuery.predicateForSamples(withStart: now.addingTimeInterval(-field.maximumAge),
            end: now, options: [.strictStartDate, .strictEndDate])
        let query = HKSampleQueryDescriptor(predicates: [.quantitySample(type: field.type, predicate: predicate)],
            sortDescriptors: [SortDescriptor(\.endDate, order: .forward)])
        return try await query.result(for: store).compactMap { sample in
            let reading = HealthReading(id: sample.uuid, value: sample.quantity.doubleValue(for: field.unit),
                date: sample.endDate, source: sample.sourceRevision.source.name)
            return field.accepts(reading, at: now) ? reading : nil
        }
    }

    private func sharedDateOfBirth() -> HealthBirthDate? {
        guard let components = try? store.dateOfBirthComponents(),
              let year = components.year, let month = components.month, let day = components.day else { return nil }
        let birthDate = HealthBirthDate(year: year, month: month, day: day)
        return birthDate.age() != nil ? birthDate : nil
    }

    /// Closest actual sample, not the latest sample. Read denial/locked data stay unknown.
    func finishHeartRate(near finish: Date) async -> HealthReading? {
        guard isAvailable else { return nil }
        let end = min(Date.now, finish.addingTimeInterval(60))
        let predicate = HKQuery.predicateForSamples(withStart: finish.addingTimeInterval(-60),
            end: end, options: [.strictStartDate, .strictEndDate])
        let query = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: HKQuantityType(.heartRate), predicate: predicate)],
            sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)])
        do {
            let samples = try await query.result(for: store)
            let unit = HKUnit.count().unitDivided(by: .minute())
            let closest = samples.filter {
                abs($0.endDate.timeIntervalSince(finish)) <= 60
                    && (40...220).contains($0.quantity.doubleValue(for: unit))
            }.min { abs($0.endDate.timeIntervalSince(finish)) < abs($1.endDate.timeIntervalSince(finish)) }
            guard let closest else { return nil }
            return HealthReading(id: closest.uuid, value: closest.quantity.doubleValue(for: unit),
                date: closest.endDate, source: closest.sourceRevision.source.name)
        } catch { return nil }
    }

    /// All actual samples for the captured interval, never a new permission request.
    /// Read denial can appear as a successful empty query; Apple keeps read access private.
    func workoutHeartRate(start: Date, end: Date, pauses: [WorkoutPause]) async -> [HealthReading]? {
        guard isAvailable, end > start, end.timeIntervalSince(start).isFinite else { return nil }
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end,
            options: [.strictStartDate, .strictEndDate])
        let query = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: HKQuantityType(.heartRate), predicate: predicate)],
            sortDescriptors: [SortDescriptor(\.endDate)])
        do {
            let samples = try await query.result(for: store)
            let unit = HKUnit.count().unitDivided(by: .minute())
            return samples.compactMap { sample -> HealthReading? in
                let bpm = sample.quantity.doubleValue(for: unit)
                guard WorkoutHeartRateWindow.includes(sample.endDate, bpm: bpm,
                    start: start, end: end, pauses: pauses) else { return nil }
                return HealthReading(id: sample.uuid, value: bpm, date: sample.endDate,
                    source: sample.sourceRevision.source.name)
            }.sorted {
                if $0.date != $1.date { return $0.date < $1.date }
                return $0.id.uuidString < $1.id.uuidString
            }
        } catch { return nil }
    }

    func currentHeartRate() async -> HeartReading? {
        guard isAvailable else { return nil }
        do {
            guard let sample = try await latest(HKQuantityType(.heartRate), unit: .count().unitDivided(by: .minute()),
                                               since: .now.addingTimeInterval(-60)),
                  (30...240).contains(sample.value) else { return nil }
            return HeartReading(date: sample.date, bpm: sample.value)
        } catch { return nil }
    }

    /// The workout's recorded readings that Apple Health doesn't already have (HealthKit saves a
    /// sensor's samples during the session itself, and an earlier export may have added them).
    /// Matched to 0.1 s, as workout files keep reading times.
    @available(iOS 26, *)
    private func exportableHeartRate(_ workout: WorkoutRecord) async -> [HeartReading] {
        guard let capture = workout.capture, let window = WorkoutHeartRateWindow(capture) else { return [] }
        let readings = capture.heartRate.filter(window.includes)
        guard !readings.isEmpty else { return [] }
        func key(_ date: Date) -> Int64 { Int64((date.timeIntervalSinceReferenceDate * SeriesPrecision.time).rounded()) }
        let existing = await workoutHeartRate(start: window.start, end: window.end, pauses: window.pauses) ?? []
        let saved = Set(existing.map { key($0.date) })
        var seen: Set<Int64> = []
        return readings.filter { !saved.contains(key($0.date)) && seen.insert(key($0.date)).inserted }
    }

    func export(_ workout: WorkoutRecord) async {
        guard isAvailable, !busy else { return }
        busy = true
        defer { busy = false }
        do {
            var types: Set<HKSampleType> = [HKObjectType.workoutType(), HKQuantityType(.distanceWalkingRunning), HKSeriesType.workoutRoute()]
            var heartRate: [HeartReading] = []
            if #available(iOS 26, *) {
                heartRate = await exportableHeartRate(workout)
                if !heartRate.isEmpty { types.insert(HKQuantityType(.heartRate)) }
            }
            try await store.requestAuthorization(toShare: types, read: [])
            guard store.authorizationStatus(for: HKObjectType.workoutType()) == .sharingAuthorized else {
                exportMessage = "Workout export isn’t allowed. Review Health → profile → Apps → EleRun."
                return
            }
            switch try await HealthWorkoutWriter.save(workout, to: store, heartRate: heartRate) {
            case .saved:
                exportMessage = "Saved to Apple Health. Re-exporting updates the same workout."
            case .confirmationUnavailable:
                exportMessage = "Save unconfirmed; the route wasn’t attached. It may already be saved. Unlock your phone and check Health before retrying. Your progress is unchanged."
            case .routeNotSaved:
                exportMessage = "Workout saved, but route wasn’t attached. Unlock your phone and check route-sharing access before retrying. Your EleRun route is unchanged."
            }
        } catch {
            exportMessage = "Couldn’t save to Apple Health. Your saved data is safe. Check Health permissions and retry."
        }
    }
}

struct HealthAccessFailure {
    let title: String
    let recovery: String
    let diagnostic: String

    init(error: any Error) {
        let systemError = error as NSError
        diagnostic = "\(systemError.domain) · \(systemError.code)\n\(systemError.localizedDescription)"
        let code = systemError.domain == HKErrorDomain ? HKError.Code(rawValue: systemError.code) : nil

        if systemError.localizedDescription.localizedCaseInsensitiveContains("entitlement") {
            title = "This app version needs a Health access fix"
            recovery = "This version needs a Health access fix. Update EleRun; don’t delete it. Changing Health switches won’t fix this."
            return
        }

        switch code {
        case .some(.errorDatabaseInaccessible):
            title = "Unlock your iPhone to use Health"
            recovery = "Unlock your iPhone, return here, and try again."
        case .some(.errorHealthDataRestricted):
            title = "Health access is restricted on this iPhone"
            recovery = "Check device restrictions or ask your administrator. Manual entries still work."
        case .some(.errorHealthDataUnavailable):
            title = "Health is unavailable right now"
            recovery = "Check that Apple Health opens, then try again here."
        case .some(.errorUserCanceled):
            title = "Health access request canceled"
            recovery = "No access request completed. Try again anytime."
        case .some(.errorInvalidArgument):
            title = "EleRun's Health request could not be completed"
            recovery = "iOS rejected the request. Share the error details for help. Don’t delete EleRun."
        default:
            title = "Health access was not completed"
            recovery = "Keep your iPhone unlocked and retry. Review existing permissions in Health."
        }
    }
}
