import Foundation
import Observation

@MainActor @Observable
final class EleRunStore {
    private(set) var state: SavedState
    var errorMessage: String?
    var celebration: String?
    @ObservationIgnored private let fileURL: URL
    @ObservationIgnored private var preservesUnreadableFile = false

    init() {
        let directory = URL.applicationSupportDirectory.appendingPathComponent("EleRun", isDirectory: true)
        fileURL = directory.appendingPathComponent("health-journal-v1.json")
        state = SavedState(profile: .fresh)
        if FileManager.default.fileExists(atPath: fileURL.path) {
            do {
                state = try JSONDecoder().decode(SavedState.self, from: Data(contentsOf: fileURL))
                if state.runnerVault == nil { _ = commit(state) }
            } catch {
                preservesUnreadableFile = true
                errorMessage = "Your saved journal could not be opened. The original is preserved; EleRun will not save over it."
                NSLog("EleRun journal could not be decoded; preserving original file.")
            }
        } else {
            state = Self.sampleState()
            _ = commit(state)
        }
    }

    var profile: RunnerProfile { state.profile }
    var workouts: [WorkoutRecord] { state.workouts.sorted { $0.date > $1.date } }
    var fitnessResults: [FitnessResult] { state.fitnessResults.sorted { $0.date < $1.date } }
    var cardioAge: Double? {
        guard let latest = fitnessResults.last else { return nil }
        return FitnessScience.cardioAge(vo2max: latest.vo2max, sex: profile.referenceSex)
    }
    var weekInterval: DateInterval {
        Calendar.current.dateInterval(of: .weekOfYear, for: Date())!
    }
    var weekMinutes: Double {
        workouts.filter { weekInterval.contains($0.date) }.reduce(0) { $0 + $1.heartMinutes }
    }
    var currentCheckIn: WeeklyCheckIn? {
        state.checkIns.first { weekInterval.contains($0.date) }
    }
    var safetyHold: Bool { currentCheckIn?.warningSymptoms == true }
    var needsEasyDay: Bool {
        guard let checkIn = currentCheckIn else { return false }
        return checkIn.energy <= 2 || checkIn.recovery == "Tired" || checkIn.restingHR >= profile.restingHR + 7
    }
    var totalKM: Double { workouts.reduce(0) { $0 + ($1.distanceKM ?? 0) } }
    var totalXP: Int { RewardJourney.xp(workouts: workouts, checkIns: state.checkIns) }
    var level: Int { RewardJourney.level(totalXP) }
    var activeDays: Int { Set(workouts.map { Calendar.current.startOfDay(for: $0.date) }).count }

    func dayMinutes(_ date: Date) -> Double {
        workouts.filter { Calendar.current.isDate($0.date, inSameDayAs: date) }
            .reduce(0) { $0 + $1.heartMinutes }
    }

    @discardableResult
    private func commit(_ next: SavedState) -> Bool {
        guard !preservesUnreadableFile else {
            errorMessage = "Your original journal is preserved. Saving is unavailable until it can be recovered."
            return false
        }
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            var saved = next
            saved.runnerVault = RunnerVault.synchronized(next)
            let data = try JSONEncoder().encode(saved)
            try data.write(to: fileURL, options: [.atomic, .completeFileProtectionUnlessOpen])
            state = saved
            return true
        } catch {
            errorMessage = "Your changes could not be saved. Please try again; your previous journal is unchanged."
            return false
        }
    }

    @discardableResult
    func saveProfile(_ profile: RunnerProfile, startFresh: Bool) -> Bool {
        var next = startFresh ? SavedState(profile: profile) : state
        next.profile = profile
        if startFresh {
            next.appearance = state.appearance
            next.preferences = state.preferences
            next.runnerVault = RunnerVault()
        }
        return commit(next)
    }

    @discardableResult
    func saveWorkout(_ workout: WorkoutRecord, endingSession: Bool = false) -> Bool {
        var next = state
        if let index = next.workouts.firstIndex(where: { $0.id == workout.id }) {
            next.workouts[index] = workout
        } else { next.workouts.append(workout) }
        if endingSession { next.activeSession = nil }
        let oldLevel = level
        guard commit(next) else { return false }
        if level > oldLevel && !state.isDemo {
            celebration = "Level \(level) unlocked. Consistency is your superpower."
        }
        return true
    }

    func deleteWorkout(_ id: UUID) {
        var next = state
        next.workouts.removeAll { $0.id == id }
        _ = commit(next)
    }

    @discardableResult
    func saveFitness(_ result: FitnessResult) -> Bool {
        let oldAge = cardioAge
        var next = state
        next.fitnessResults.append(result)
        guard commit(next) else { return false }
        if let oldAge, let newAge = cardioAge, newAge < oldAge - 0.5, !state.isDemo {
            celebration = newAge <= Double(profile.age) && oldAge > Double(profile.age)
                ? "A milestone worth celebrating. Your estimated fitness age has reached your age or below!"
                : "Your estimated fitness age improved. Celebrate the progress, not just the number."
        }
        return true
    }

    func deleteFitness(_ id: UUID) {
        var next = state
        next.fitnessResults.removeAll { $0.id == id }
        _ = commit(next)
    }

    @discardableResult
    func saveCheckIn(_ checkIn: WeeklyCheckIn) -> Bool {
        var next = state
        next.checkIns.removeAll { weekInterval.contains($0.date) }
        next.checkIns.append(checkIn)
        if let weight = checkIn.weightKG { next.profile.weightKG = weight }
        if let waist = checkIn.waistInches { next.profile.waistInches = waist }
        if let systolic = checkIn.systolic, let diastolic = checkIn.diastolic {
            next.profile.systolic = systolic
            next.profile.diastolic = diastolic
        }
        return commit(next)
    }

    func setPreferences(_ preferences: RunnerPreferences) {
        var next = state
        next.preferences = preferences
        _ = commit(next)
    }

    @discardableResult
    func saveRunnerVault(_ vault: RunnerVault) -> Bool {
        var next = state
        next.runnerVault = vault
        return commit(next)
    }

    @discardableResult
    func equipRunnerReward(_ item: RunnerReward) -> Bool {
        var vault = runnerVault
        guard vault.owns(item) else { return false }
        vault.equipped[item.slot.rawValue] = item.id
        if !vault.acknowledged.contains(item.id) { vault.acknowledged.append(item.id) }
        return saveRunnerVault(vault)
    }

    @discardableResult
    func acknowledgeRunnerRewards(_ ids: [String]) -> Bool {
        var vault = runnerVault
        vault.acknowledged = Array(Set(vault.acknowledged + ids)).sorted()
        return saveRunnerVault(vault)
    }

    func setAppearance(_ appearance: Appearance) {
        var next = state
        next.appearance = appearance
        _ = commit(next)
    }

    @discardableResult
    func beginSession(_ kind: WorkoutKind) -> Bool {
        guard !safetyHold else { return false }
        var next = state
        next.activeSession = ActiveSession(startedAt: Date(), kind: kind, resumedAt: Date(), goalMinutes: sessionMinutes)
        return commit(next)
    }

    func togglePause() {
        guard var session = state.activeSession else { return }
        if session.isPaused { session.resumedAt = Date() }
        else { session.accumulated = session.elapsed(at: Date()); session.resumedAt = nil }
        var next = state
        next.activeSession = session
        _ = commit(next)
    }

    func pauseSession() {
        if state.activeSession?.isPaused == false { togglePause() }
    }

    func discardSession() {
        var next = state
        next.activeSession = nil
        _ = commit(next)
    }

    private static func sampleState() -> SavedState {
        let calendar = Calendar.current
        let week = calendar.dateInterval(of: .weekOfYear, for: Date())!.start
        var result = SavedState(profile: .sample)
        result.isDemo = true
        let todayIndex = calendar.dateComponents([.day], from: week, to: Date()).day ?? 0
        let offsets = [max(0, todayIndex - 4), max(0, todayIndex - 2), todayIndex]
        result.workouts = offsets.enumerated().map { index, offset in
            WorkoutRecord(date: calendar.date(byAdding: .day, value: offset, to: week)!,
                title: ["Morning miles", "A little stronger", "Walk & jog"][index],
                seconds: [1800.0, 1680.0, 1800.0][index], distanceKM: [3.1, 3.4, 3.2][index], effort: .moderate)
        }
        result.fitnessResults = [37.2, 37.7, 38.1, 38.6, 39.0, 39.4].enumerated().map { index, value in
            FitnessResult(date: calendar.date(byAdding: .day, value: -35 + index * 7, to: Date())!,
                vo2max: value, source: "Sample fitness result")
        }
        return result
    }
}
