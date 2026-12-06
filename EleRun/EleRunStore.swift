import Foundation
import Observation

@MainActor @Observable
final class EleRunStore {
    static let shared = EleRunStore()
    @ObservationIgnored lazy var runtime = WorkoutRuntime(journal: self)
    @ObservationIgnored let health = HealthManager()
    private(set) var state: SavedState
    private(set) var currentDate = Date.now
    func refreshCurrentDate() { currentDate = .now }
    var errorMessage: String?
    var celebration: String?
    @ObservationIgnored private let fileURL: URL
    @ObservationIgnored private var preservesUnreadableFile = false
    @ObservationIgnored var journalDidSave: (() -> Void)?
    var canBackUpJournal: Bool { !preservesUnreadableFile }

    init() {
        let directory = URL.applicationSupportDirectory.appendingPathComponent("EleRun", isDirectory: true)
        fileURL = directory.appendingPathComponent("health-journal-v1.json")
        state = SavedState(profile: .fresh)
        if FileManager.default.fileExists(atPath: fileURL.path) {
            do {
                state = try JSONDecoder().decode(SavedState.self, from: Data(contentsOf: fileURL))
                if state.runnerVault == nil || state.profile.ageSetAt == nil { _ = commit(state) }
            } catch {
                preservesUnreadableFile = true
                errorMessage = "Your saved data could not be opened. The original is preserved; EleRun will not save over it."
                NSLog("EleRun journal could not be decoded; preserving original file.")
            }
        } else {
            state = Self.sampleState()
            if commit(state) { JournalRestoreGuard.markNewSample(state) }
        }
        if var session = state.activeSession {
            // A relaunched process cannot know movement since its last checkpoint.
            let last = session.checkpoint ?? session.startedAt
            session.accumulated = session.elapsed(at: last)
            session.resumedAt = nil
            session.autoPaused = false
            session.recovered = true
            session.capture?.pauses.append(.init(start: last))
            var next = state
            next.activeSession = session
            _ = commit(next)
        }
    }

    var profile: RunnerProfile { resolvedProfile }
    var needsProfileSetup: Bool { state.isDemo || !state.profile.hasBasicInfo }
    var displayName: String { state.isDemo ? "" : profile.name.trimmingCharacters(in: .whitespacesAndNewlines) }
    var workouts: [WorkoutRecord] { state.workouts.sorted { $0.date > $1.date } }
    var fitnessResults: [FitnessResult] {
        var results: [UUID: FitnessResult] = [:]
        for result in healthFitnessResults + state.fitnessResults where result.isReliable {
            results[result.id] = result
        }
        return results.values.sorted {
            $0.date == $1.date ? $0.id.uuidString < $1.id.uuidString : $0.date < $1.date
        }
    }
    var cardioAge: Double? {
        guard let vo2 = currentVO2 else { return nil }
        return FitnessScience.cardioAge(vo2max: vo2, sex: profile.referenceSex)
    }
    var weekInterval: DateInterval {
        Calendar.current.dateInterval(of: .weekOfYear, for: Date())!
    }
    var weekActivityDays: [Date] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let daysSinceMonday = (calendar.component(.weekday, from: today) + 5) % 7
        guard let monday = calendar.date(byAdding: .day, value: -daysSinceMonday, to: today) else { return [] }
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: monday) }
    }
    var weekWorkouts: [WorkoutRecord] {
        let calendar = Calendar.current
        let days = Set(weekActivityDays.map { calendar.startOfDay(for: $0) })
        return workouts.filter { days.contains(calendar.startOfDay(for: $0.date)) }
    }
    var weekMinutes: Double {
        weekWorkouts.reduce(0) { $0 + $1.heartMinutes }
    }
    var currentCheckIn: WeeklyCheckIn? {
        state.checkIns.first { weekInterval.contains($0.date) }
    }
    var safetyHold: Bool { TrainingEngine.hasWarningSymptoms(state: state, at: .now) }

    @discardableResult
    func resolveRecordedSymptoms() -> Bool {
        guard safetyHold,
              let latest = state.checkIns.filter({ $0.date <= .now }).max(by: { $0.date < $1.date }),
              let index = state.checkIns.firstIndex(where: { $0.id == latest.id }) else { return true }
        var next = state
        // Explicit acknowledgement only; an ordinary check-in save never clears a hold.
        next.checkIns[index].warningSymptoms = false
        next.checkIns[index].chestPain = false
        next.checkIns[index].dizziness = false
        next.checkIns[index].movementPain = false
        return commit(next)
    }

    var needsEasyDay: Bool {
        guard let checkIn = currentCheckIn else { return false }
        return checkIn.energy <= 2 || checkIn.recovery == "Tired" || checkIn.restingHR >= profile.restingHR + 7
    }
    var totalKM: Double { workouts.compactMap(\.completedDistanceKM).reduce(0, +) }
    var totalXP: Int { RewardJourney.xp(workouts: workouts, checkIns: state.checkIns) }
    var level: Int { RewardJourney.level(totalXP) }
    var activeDays: Int { Set(workouts.map { Calendar.current.startOfDay(for: $0.date) }).count }

    func dayMinutes(_ date: Date) -> Double {
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: date)
        return workouts.filter { calendar.startOfDay(for: $0.date) == day }
            .reduce(0) { $0 + $1.heartMinutes }
    }

    @discardableResult
    func commit(_ next: SavedState) -> Bool {
        guard !preservesUnreadableFile else {
            errorMessage = "Your original data is preserved. Saving is unavailable until it can be recovered."
            return false
        }
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            var saved = next
            // Also covers older backups restored after launch. Never replace old data.
            if saved.profile.ageSetAt == nil { saved.profile.ageSetAt = .now }
            saved.runnerVault = RunnerVault.synchronized(next)
            if let name = saved.preferences?.appTheme,
               let theme = AppColorway.all.first(where: { $0.id == name }),
               saved.runnerVault?.owns(theme) != true {
                saved.preferences?.appTheme = "Ember"
            }
            let data = try JSONEncoder().encode(saved)
            try data.write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            state = saved
            journalDidSave?()
            return true
        } catch {
            errorMessage = "Your changes could not be saved. Please try again; your previous data is unchanged."
            return false
        }
    }

    @discardableResult
    func saveProfile(_ profile: RunnerProfile, startFresh: Bool, ageWasEdited: Bool = false) -> Bool {
        refreshCurrentDate()
        var next = startFresh ? SavedState(profile: profile) : state
        var savedProfile = profile
        let draftDate = profile.ageSetAt ?? currentDate
        let priorAge = healthBirthDate?.age(at: draftDate) ?? state.profile.currentAge(at: draftDate)
        let changedAge = ageWasEdited || (!startFresh && profile.age != priorAge)
        if startFresh || changedAge {
            savedProfile.ageSetAt = currentDate
        } else {
            // Other edits must not re-anchor age or copy a Health age over manual age.
            savedProfile.age = state.profile.age
            savedProfile.ageSetAt = state.profile.ageSetAt
        }
        if !startFresh {
            var preferences = preferences
            var selected = Set(preferences.healthPreferredFields ?? [])
            if changedAge { selected.remove(HealthBirthDate.preferenceKey) }
            let previous = resolvedProfile
            let changes: [(HealthField, Bool)] = [(.height, profile.heightCM != previous.heightCM),
                (.weight, profile.weightKG != previous.weightKG), (.waist, profile.waistInches != previous.waistInches),
                (.restingHR, profile.restingHR != previous.restingHR)]
            for (field, changed) in changes where changed { selected.remove(field.rawValue) }
            if selected.contains(HealthField.height.rawValue) { savedProfile.heightCM = state.profile.heightCM }
            if selected.contains(HealthField.weight.rawValue) { savedProfile.weightKG = state.profile.weightKG }
            if selected.contains(HealthField.waist.rawValue) { savedProfile.waistInches = state.profile.waistInches }
            if selected.contains(HealthField.restingHR.rawValue) { savedProfile.restingHR = state.profile.restingHR }
            preferences.healthPreferredFields = Array(selected)
            next.preferences = preferences
        }
        next.profile = savedProfile
        if startFresh {
            next.appearance = state.appearance
            next.preferences = state.preferences
            next.preferences?.healthPreferredFields?.removeAll { $0 == HealthBirthDate.preferenceKey }
            next.runnerVault = RunnerVault()
        }
        guard commit(next) else { return false }
        if startFresh { runtime.stop() }
        return true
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
        if endingSession { runtime.stop() }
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
        if let test = result.fieldTest {
            guard let estimate = test.estimate, abs(estimate - result.vo2max) < 0.0001,
                  result.source == test.sourceKey else {
                errorMessage = test.validationIssue ?? "The test inputs do not match the calculated estimate. No result was saved."
                return false
            }
        }
        var next = state
        var journey = next.fitnessJourney ?? FitnessJourney()
        if !state.fitnessResults.contains(where: { $0.id == result.id }) {
            // The journey retains its same-source rule across the merged timeline.
            journey.consider(result, previous: fitnessResults, profile: profile, isDemo: state.isDemo)
        }
        next.fitnessJourney = journey
        if let index = next.fitnessResults.firstIndex(where: { $0.id == result.id }) {
            next.fitnessResults[index] = result
        } else { next.fitnessResults.append(result) }
        return commit(next)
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
        var preferences = preferences
        var fields = Set(preferences.healthPreferredFields ?? [])
        if checkIn.weightKG != nil { fields.remove(HealthField.weight.rawValue) }
        if checkIn.waistInches != nil { fields.remove(HealthField.waist.rawValue) }
        preferences.healthPreferredFields = Array(fields)
        next.preferences = preferences
        guard commit(next) else { return false }
        if checkIn.warningSymptoms { pauseSession() }
        return true
    }

    func setPreferences(_ preferences: RunnerPreferences) {
        var next = state
        var allowed = preferences
        let vault = runnerVault
        if let theme = AppColorway.all.first(where: { $0.id == preferences.appTheme }), !vault.owns(theme) {
            allowed.appTheme = self.preferences.appTheme
        } else if !AppColorway.all.contains(where: { $0.id == preferences.appTheme }) {
            allowed.appTheme = "Ember"
        }
        next.preferences = allowed
        _ = commit(next)
    }

    @discardableResult
    func saveRunnerVault(_ proposed: RunnerVault) -> Bool {
        let current = runnerVault
        var vault = current
        // UI edits may change a look, never mint ownership or skip a step.
        vault.soundEnabled = proposed.soundEnabled
        vault.acknowledged = Array(Set(current.acknowledged + proposed.acknowledged.filter {
            current.earned.contains($0) || current.hasUnlocked($0)
        })).sorted()
        for (slot, id) in proposed.equipped where current.equipped[slot] != id {
            guard let item = RunnerCatalog.item(id), item.slot.rawValue == slot, current.owns(item) else { return false }
            vault.equipped[slot] = id
        }
        if proposed.poseID != current.poseID {
            guard let pose = RunnerPose.all.first(where: { $0.id == proposed.poseID }), current.owns(pose) else { return false }
            vault.poseID = pose.id
        }
        for slot in RunnerSlot.colorTargets {
            let key = slot.rawValue
            let color = proposed.gearColors?[key]
            if color != current.gearColors?[key], let color {
                let solid = RunnerSolidColor.all.first { $0.hex == color }
                guard current.ownsColorWheel || solid.map({ current.hasUnlocked($0.id) || $0.id == "finish-stone" }) == true else { return false }
            }
        }
        vault.gearColors = proposed.gearColors
        vault.trackedID = RunnerUnlockPath.next(in: current)?.id
        var next = state
        next.runnerVault = vault
        return commit(next)
    }

    @discardableResult
    func equipRunnerReward(_ item: RunnerReward) -> Bool {
        var vault = runnerVault
        guard vault.owns(item) else { return false }
        vault.equipped[item.slot.rawValue] = item.id
        vault.gearColors?[item.slot.rawValue] = nil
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
        startSession(kind: kind, plan: trainingPlan(at: .now, kind: kind))
    }

    func repeatSession(_ workout: WorkoutRecord) -> Bool {
        guard state.workouts.contains(where: { $0.id == workout.id }),
              let plan = workout.repeatPlan else { return false }
        return startSession(kind: plan.workoutKind, plan: plan)
    }

    private func startSession(kind: WorkoutKind, plan: TrainingPlan) -> Bool {
        guard !safetyHold, state.activeSession == nil else { return false }
        var next = state
        var selectedPreferences = preferences
        selectedPreferences.preferredWorkout = kind
        next.preferences = selectedPreferences
        let now = Date.now
        // New identity, zero elapsed time and an empty capture. Never reuse the last route.
        var session = ActiveSession(startedAt: now, kind: kind, resumedAt: now, goalMinutes: plan.minutes)
        session.plan = plan
        session.options = workoutOptions
        session.checkpoint = now
        session.capture = WorkoutCapture(mode: workoutOptions.mode, startedAt: now)
        next.activeSession = session
        guard commit(next) else { return false }
        runtime.attach(to: session)
        return true
    }

    func setSessionVoice(_ enabled: Bool) {
        updateSessionCoaching { $0.voice = enabled }
    }

    func setSessionCoach(_ coach: CoachVoice) {
        guard CoachRecordingLibrary.availableVoices.contains(coach) else { return }
        updateSessionCoaching { $0.coachVoice = coach }
    }

    func setSessionChatty(_ enabled: Bool) {
        updateSessionCoaching { $0.chatty = enabled }
    }

    private func updateSessionCoaching(_ change: (inout WorkoutOptions) -> Void) {
        guard var session = state.activeSession else { return }
        let previous = session.options ?? WorkoutOptions(mode: .indoor, voice: false, autoPause: false)
        var options = previous
        change(&options)
        guard options != previous else { return }
        session.options = options
        session.capture = runtime.capture ?? session.capture
        session.checkpoint = .now
        var next = state
        next.activeSession = session
        guard commit(next) else { return }
        runtime.coachingChanged(session)
    }

    func setSessionAutoPause(_ enabled: Bool) {
        guard var session = state.activeSession, var options = session.options,
              options.mode == .outdoor, options.autoPause != enabled else { return }
        options.autoPause = enabled
        session.options = options
        // Turning off automatic control must not resume a paused workout.
        if !enabled { session.autoPaused = false }
        session.capture = runtime.capture ?? session.capture
        session.checkpoint = .now
        var next = state
        next.activeSession = session
        guard commit(next) else { return }
        runtime.autoPauseChanged(session)
    }

    func togglePause() {
        guard let session = state.activeSession else { return }
        setSessionPaused(!session.isPaused, automatic: false)
    }

    func setSessionPaused(_ paused: Bool, automatic: Bool) {
        guard var session = state.activeSession, session.isPaused != paused,
              paused || !safetyHold else { return }
        let now = Date.now
        session.capture = runtime.capture ?? session.capture
        if paused {
            session.accumulated = session.elapsed(at: now)
            session.resumedAt = nil
        } else { session.resumedAt = now }
        session.autoPaused = automatic && paused
        session.checkpoint = now
        var next = state
        next.activeSession = session
        guard commit(next) else { return }
        runtime.pauseChanged(session, manual: !automatic)
    }

    func pauseSession() {
        setSessionPaused(true, automatic: false)
    }

    func discardSession() {
        var next = state
        next.activeSession = nil
        if commit(next) { runtime.stop() }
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
                title: ["Morning walk", "Afternoon workout", "Walk & jog"][index],
                seconds: [1800.0, 1680.0, 1800.0][index], distanceKM: [3.1, 3.4, 3.2][index], effort: .moderate)
        }
        result.fitnessResults = [37.2, 37.7, 38.1, 38.6, 39.0, 39.4].enumerated().map { index, value in
            FitnessResult(date: calendar.date(byAdding: .day, value: -35 + index * 7, to: Date())!,
                vo2max: value, source: "Sample fitness result")
        }
        return result
    }
}
