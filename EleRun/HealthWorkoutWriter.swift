import Foundation
import HealthKit

@MainActor
enum HealthWorkoutWriter {
    enum ExportResult {
        case saved
        case confirmationUnavailable
        case routeNotSaved
    }

    static func save(_ record: WorkoutRecord, to store: HKHealthStore) async throws -> ExportResult {
        let config = HKWorkoutConfiguration()
        config.activityType = record.training?.stage == 0 || record.title.lowercased().contains("walk") && record.training == nil ? .walking : .running
        config.locationType = record.capture?.mode == .outdoor ? .outdoor : .indoor
        let builder = HKWorkoutBuilder(healthStore: store, configuration: config, device: .local())
        let captured = record.capture
        let originalTiming = captured?.startedAt == record.date && abs((captured?.recordedSeconds ?? -1) - record.seconds) < 0.5
        let end = originalTiming ? (captured?.finishedAt ?? record.date.addingTimeInterval(record.seconds)) : record.date.addingTimeInterval(record.seconds)
        try await builder.beginCollection(at: record.date)
        try await builder.addMetadata([
            HKMetadataKeySyncIdentifier: "elerun.\(record.id.uuidString)",
            HKMetadataKeySyncVersion: Int(Date.now.timeIntervalSince1970 * 1000),
            HKMetadataKeyWasUserEntered: record.capture == nil || record.distanceWasEdited == true || !originalTiming,
            "EleRunWorkoutTitle": record.title
        ])
        if originalTiming, let pauses = captured?.pauses {
            var events: [HKWorkoutEvent] = []
            for pause in pauses where pause.start >= record.date && pause.start <= end {
                events.append(HKWorkoutEvent(type: .pause, dateInterval: DateInterval(start: pause.start, duration: 0), metadata: nil))
                if let resume = pause.end, resume <= end, resume >= pause.start {
                    events.append(HKWorkoutEvent(type: .resume, dateInterval: DateInterval(start: resume, duration: 0), metadata: nil))
                }
            }
            if !events.isEmpty { try await builder.addWorkoutEvents(events) }
        }
        let distanceType = HKQuantityType(.distanceWalkingRunning)
        if let km = record.distanceKM, km > 0,
           store.authorizationStatus(for: distanceType) == .sharingAuthorized {
            let sample = HKQuantitySample(type: distanceType, quantity: HKQuantity(unit: .meter(), doubleValue: km * 1000),
                                          start: record.date, end: end)
            try await builder.addSamples([sample])
        }
        try await builder.endCollection(at: end)
        guard let workout = try await builder.finishWorkout() else { return .confirmationUnavailable }
        let points = captured?.points ?? []
        // Workout files keep point times to 0.1 s, so a point may sit up to 0.05 s outside the
        // recorded interval; it is placed at that edge. Never retime a real GPS route to fit an
        // edited date/duration.
        let rounding = 0.5 / SeriesPrecision.time + 0.000_001
        if originalTiming, points.count > 1,
           points.allSatisfy({ $0.date >= record.date.addingTimeInterval(-rounding) && $0.date <= end.addingTimeInterval(rounding) }),
           store.authorizationStatus(for: HKSeriesType.workoutRoute()) == .sharingAuthorized {
            do {
                let route = HKWorkoutRouteBuilder(healthStore: store, device: .local())
                try await route.insertRouteData(points.map { point in
                    var placed = point
                    placed.date = min(max(point.date, record.date), end)
                    return placed.location
                })
                _ = try await route.finishRoute(with: workout, metadata: nil)
            } catch {
                // The workout is already saved even when its route cannot be attached.
                return .routeNotSaved
            }
        }
        return .saved
    }
}
