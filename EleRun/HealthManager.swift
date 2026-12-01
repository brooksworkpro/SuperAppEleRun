import Foundation
import HealthKit
import Observation

@MainActor @Observable
final class HealthManager {
    let store = HKHealthStore()
    var busy = false
    var message: String?
    var exportMessage: String?
    var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    private var readTypes: Set<HKObjectType> {
        Set(HealthField.allCases.map { $0.type as HKObjectType } + [HKQuantityType(.heartRate)])
    }

    func connect(journal: EleRunStore) async {
        guard isAvailable, !busy else { return }
        busy = true
        defer { busy = false }
        do {
            try await store.requestAuthorization(toShare: [HKObjectType.workoutType()], read: readTypes)
            var preferences = journal.preferences
            preferences.healthRequested = true
            journal.setPreferences(preferences)
            await refresh(journal: journal)
        } catch {
            message = "Apple Health could not be opened. Your journal and manual entries are unchanged. Try again or review access in the Health app."
        }
    }

    func refresh(journal: EleRunStore) async {
        guard isAvailable, journal.preferences.healthRequested == true else { return }
        do {
            var readings: [String: HealthReading] = [:]
            for field in HealthField.allCases {
                if let sample = try await latest(field.type, unit: field.unit, since: .now.addingTimeInterval(-field.maximumAge)),
                   field.validRange.contains(sample.value), sample.value.isFinite {
                    readings[field.rawValue] = sample
                }
            }
            guard journal.preferences.healthRequested == true else { return }
            journal.saveHealthSnapshot(HealthSnapshot(refreshedAt: .now, readings: readings))
            message = readings.isEmpty
                ? "No recent shared samples were returned. Health keeps read permissions private; review Data Access & Devices in Apple Health if you expected data."
                : "Available samples refreshed. Your entries keep priority unless you explicitly choose Apple Health for a field."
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

    func currentHeartRate() async -> HeartReading? {
        guard isAvailable else { return nil }
        do {
            guard let sample = try await latest(HKQuantityType(.heartRate), unit: .count().unitDivided(by: .minute()),
                                               since: .now.addingTimeInterval(-60)),
                  (30...240).contains(sample.value) else { return nil }
            return HeartReading(date: sample.date, bpm: sample.value)
        } catch { return nil }
    }

    func export(_ workout: WorkoutRecord) async {
        guard isAvailable, !busy else { return }
        busy = true
        defer { busy = false }
        do {
            let types: Set<HKSampleType> = [HKObjectType.workoutType(), HKQuantityType(.distanceWalkingRunning), HKSeriesType.workoutRoute()]
            try await store.requestAuthorization(toShare: types, read: [])
            guard store.authorizationStatus(for: HKObjectType.workoutType()) == .sharingAuthorized else {
                exportMessage = "Workout saving is not permitted. You can change this in Apple Health › Data Access & Devices › EleRun."
                return
            }
            switch try await HealthWorkoutWriter.save(workout, to: store) {
            case .saved:
                exportMessage = "Saved to Apple Health. Exporting this workout again updates the same EleRun workout rather than creating a duplicate."
            case .confirmationUnavailable:
                exportMessage = "Apple Health finished the save request but could not return the workout for confirmation or route attachment. It may already be saved. Unlock your iPhone and check Apple Health before retrying. Your EleRun journal is safe."
            case .routeNotSaved:
                exportMessage = "Your workout was saved to Apple Health, but its route could not be attached. Unlock your iPhone and review route-sharing access before exporting again. Your EleRun route is unchanged."
            }
        } catch {
            exportMessage = "The workout could not be saved to Apple Health. Your EleRun journal is safe. Check Health permissions and try again."
        }
    }
}
