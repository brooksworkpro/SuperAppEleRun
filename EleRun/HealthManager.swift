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
    var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    private var readTypes: Set<HKObjectType> {
        Set(HealthField.allCases.map { $0.type as HKObjectType } + [HKQuantityType(.heartRate)])
    }

    /// Called when the user enters a Health feature, never at cold app launch.
    func prepare(journal: EleRunStore) async {
        guard isAvailable, !busy, journal.preferences.healthRequested != false else { return }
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
                ? "No recent shared samples were returned. Apple keeps read permissions private. To review sharing, open Health → your profile picture → Apps → EleRun."
                : "Shared readings refreshed and used automatically for selected fields. Your saved manual entries remain available."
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
            recovery = "iOS reports that this installed version is missing required app permissions for Apple Health. A corrected app build is needed. Deleting EleRun or changing Health switches will not fix this."
            return
        }

        switch code {
        case .some(.errorDatabaseInaccessible):
            title = "Unlock your iPhone to use Health"
            recovery = "Health data is locked right now. Unlock your iPhone, return to this screen and try again."
        case .some(.errorHealthDataRestricted):
            title = "Health access is restricted on this iPhone"
            recovery = "A device restriction is preventing Health access. If this is a managed iPhone, check with its administrator. Your manual journal still works."
        case .some(.errorHealthDataUnavailable):
            title = "Health is unavailable right now"
            recovery = "Open Apple's Health app to check that it is available on this device, then return to EleRun and try again."
        case .some(.errorUserCanceled):
            title = "Health access request canceled"
            recovery = "No new access request was completed. You can try again whenever you are ready."
        case .some(.errorInvalidArgument):
            title = "EleRun's Health request could not be completed"
            recovery = "iOS rejected the request. The error details below can help identify what needs correcting in the app. You do not need to delete EleRun."
        default:
            title = "Health access was not completed"
            recovery = "iOS could not complete the permission request. Keep your iPhone unlocked and try again. If you already chose permissions, review them in Health using the instructions below."
        }
    }
}
