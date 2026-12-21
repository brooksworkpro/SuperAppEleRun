import Foundation

/// The editor and finish questions share the same reviewed-value and commit path.
struct WorkoutSaveDraft {
    let original: WorkoutRecord
    let units: RunUnits
    var title: String
    var date: Date
    var minutes: Double
    var distance: String
    var effort: Effort
    var note: String
    var feeling: WorkoutFeeling?

    init(record: WorkoutRecord, units: RunUnits) {
        original = record
        self.units = units
        title = record.title
        date = record.date
        minutes = record.seconds / 60
        distance = Self.distanceText(record, units: units)
        effort = record.effort
        note = record.note
        feeling = record.training?.feeling
    }

    private static func distanceText(_ record: WorkoutRecord, units: RunUnits) -> String {
        record.completedDistanceKM.map {
            units.distanceValue($0).formatted(.number.precision(.fractionLength(0...3)).grouping(.never))
        } ?? ""
    }

    var originalDistanceText: String { Self.distanceText(original, units: units) }
    var reviewedDistanceKM: Double? {
        if distance == originalDistanceText { return original.completedDistanceKM }
        let input = distance.trimmingCharacters(in: .whitespacesAndNewlines)
        return Double(input.replacingOccurrences(of: ",", with: "."))
            .map { $0 * units.metersPerDistance / 1000 }
    }

    var reviewedTiming: WorkoutRecord {
        var workout = original
        workout.date = date
        if minutes.isFinite, minutes >= 0, minutes <= 1440 { workout.seconds = minutes * 60 }
        if date != original.date { workout.endedAt = nil }
        return workout
    }

    var distanceValidation: String? {
        let input = distance.trimmingCharacters(in: .whitespacesAndNewlines)
        if distance != originalDistanceText && !input.isEmpty {
            guard let parsedDistance = reviewedDistanceKM, parsedDistance.isFinite,
                  parsedDistance > 0, parsedDistance <= 500 else {
                let maximum = ((500 * units.distanceValue(1) * 1000).rounded(.down) / 1000)
                    .formatted(.number.precision(.fractionLength(0...3)).grouping(.never))
                return "Enter a distance above 0, up to \(maximum) \(units.distanceSymbol), or leave blank."
            }
        }
        return nil
    }

    @MainActor
    func save(in store: EleRunStore, endingSession: Bool = false) -> Result<WorkoutSaveReceipt, WorkoutSaveFailure> {
        guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              minutes.isFinite, minutes >= 1.0 / 60, minutes <= 1440 else {
            return .failure(WorkoutSaveFailure(message: "Add a workout name and an active time from 1 second to 24 hours."))
        }
        if let message = distanceValidation { return .failure(WorkoutSaveFailure(message: message)) }
        var record = reviewedTiming
        record.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        record.distanceKM = reviewedDistanceKM
        record.distanceWasEdited = original.distanceWasEdited == true || (distance != originalDistanceText && original.capture != nil)
        record.effort = effort
        record.note = note
        record.training?.feeling = feeling
        // A Health check may finish while this edit draft is open. Keep its readings
        // without replacing any reviewed fields or changing the recorded interval.
        if let latest = store.state.workouts.first(where: { $0.id == original.id })?.capture,
           var capture = record.capture,
           WorkoutHeartRateWindow(capture) == WorkoutHeartRateWindow(latest) {
            capture.heartRate = latest.heartRate
            capture.heartRateSource = latest.heartRateSource
            capture.series = latest.series
            record.capture = capture
        }
        let wasExisting = store.state.workouts.contains { $0.id == original.id }
        let oldVault = store.runnerVault
        let oldUnlocks = Set(RunnerUnlockPath.all.filter { oldVault.hasUnlocked($0.id) }.map(\.id))
        let oldMedals = Set(RunBadge.badges(store: store).filter(\.earned).map(\.id))
        let ghostLead = endingSession && store.state.activeSession?.id == record.id
            ? store.runtime.ghost?.leadAtLastFix(record) : nil
        guard store.saveWorkout(record, endingSession: endingSession) else {
            return .failure(WorkoutSaveFailure(message: store.errorMessage ?? "This workout could not be saved. Your review is still here; please try again."))
        }
        let message = store.celebration
        store.celebration = nil
        let showsSummary = endingSession || !wasExisting
        var unlocks: [RunnerUnlockStep] = []
        var medals: [RunBadge] = []
        if showsSummary && !store.state.isDemo {
            let vault = store.runnerVault
            unlocks = RunnerUnlockPath.all.filter { !oldUnlocks.contains($0.id) && vault.hasUnlocked($0.id) }
            medals = RunBadge.badges(store: store).filter { $0.earned && !oldMedals.contains($0.id) }
        }
        return .success(WorkoutSaveReceipt(workoutID: record.id, showsSummary: showsSummary,
            unlocks: unlocks, medals: medals,
            levelMessage: showsSummary && store.state.isDemo ? nil : message,
            pendingRewards: !store.state.isDemo ? store.runnerVault.pending : [], ghostLead: ghostLead))
    }
}

struct WorkoutSaveFailure: Error { let message: String }

struct WorkoutSaveReceipt {
    let workoutID: UUID
    let showsSummary: Bool
    let unlocks: [RunnerUnlockStep]
    let medals: [RunBadge]
    let levelMessage: String?
    let pendingRewards: [RunnerReward]
    var ghostLead: Int? = nil
}
