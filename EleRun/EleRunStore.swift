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
    /// Increments after Erase all data so the root view can reopen the first-run welcome.
    private(set) var eraseCount = 0
    let exportRecord = DataExportRecord()
    private(set) var checkingWorkoutHeartRate: Set<UUID> = []
    @ObservationIgnored private let fileURL: URL
    @ObservationIgnored private let activeSessionURL: URL
    @ObservationIgnored private var preservesUnreadableFile = false
    @ObservationIgnored private var preservesUnreadableSessionFile = false
    @ObservationIgnored private var journalHasLegacySession = false
    var canSaveJournal: Bool { !preservesUnreadableFile }

    init() {
        let directory = URL.applicationSupportDirectory.appendingPathComponent("EleRun", isDirectory: true)
        fileURL = directory.appendingPathComponent("health-journal-v1.json")
        activeSessionURL = directory.appendingPathComponent("active-session.json")
        state = SavedState(profile: .fresh)
        let hasJournal = FileManager.default.fileExists(atPath: fileURL.path)
        let hasCheckpoint = FileManager.default.fileExists(atPath: activeSessionURL.path)
        if hasJournal {
            do {
                state = try JSONDecoder().decode(SavedState.self, from: Data(contentsOf: fileURL))
                journalHasLegacySession = state.activeSession != nil
            } catch {
                preservesUnreadableFile = true
                errorMessage = "Your saved data could not be opened. The original is preserved; EleRun will not save over it."
                NSLog("EleRun journal could not be decoded; preserving original file.")
            }
        } else if !hasCheckpoint { state = Self.sampleState() }
        guard !preservesUnreadableFile else { return }
        restoreActiveSession()
        if !hasJournal || journalHasLegacySession || state.runnerVault == nil || state.runnerVault?.celebratedThemes == nil || state.profile.ageSetAt == nil {
            commit(state)
        }
    }

    private func restoreActiveSession() {
        var candidates = state.activeSession.map { [$0] } ?? []
        if FileManager.default.fileExists(atPath: activeSessionURL.path) {
            do {
                candidates.append(try JSONDecoder().decode(ActiveSession.self, from: Data(contentsOf: activeSessionURL)))
            } catch {
                preservesUnreadableSessionFile = true
                do {
                    try quarantineUnreadableSessionFile()
                    errorMessage = "Your unfinished workout couldn’t be recovered. Its recovery file has been preserved. You can keep using EleRun."
                } catch {
                    errorMessage = "Your unfinished workout couldn’t be recovered. Its file is preserved but couldn’t be renamed. Your other data can still save and back up."
                    NSLog("EleRun unreadable workout checkpoint could not be renamed; preserving original file.")
                }
            }
        }
        candidates.removeAll { session in state.workouts.contains { $0.id == session.id } }
        // A migrated sidecar may be newer than the legacy session left by an interrupted write.
        guard var session = candidates.max(by: {
            ($0.checkpoint ?? $0.startedAt) < ($1.checkpoint ?? $1.startedAt)
        }) else {
            state.activeSession = nil
            return
        }
        // A relaunched process cannot know movement since its last checkpoint.
        let last = session.checkpoint ?? session.startedAt
        session.accumulated = session.elapsed(at: last)
        session.resumedAt = nil
        session.autoPaused = false
        session.recovered = true
        session.capture?.pauses.append(.init(start: last))
        state.activeSession = session
        _ = checkpointSession(session)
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
    func commit(_ next: SavedState, forceWrite: Bool = false) -> Bool {
        guard canSaveJournal else {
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
            // Migrate legacy recovery data before removing its only journal copy.
            if journalHasLegacySession, let session = saved.activeSession { try writeSessionFile(session) }
            var diskState = saved
            diskState.activeSession = nil
            var previous = state
            previous.activeSession = nil
            let changed = forceWrite || journalHasLegacySession || diskState != previous
                || !FileManager.default.fileExists(atPath: fileURL.path)
            if changed {
                let data = try JSONEncoder().encode(diskState)
                try data.write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            }
            state = saved
            journalHasLegacySession = false
            // A finished workout is durable before its recovery copy is removed.
            if saved.activeSession == nil {
                do { try removeSessionFile() }
                catch {
                    errorMessage = "Your data is saved, but the old workout recovery file couldn’t be removed."
                    NSLog("EleRun saved journal; workout checkpoint cleanup failed.")
                }
            }
            return true
        } catch {
            errorMessage = "Your changes could not be saved. Please try again; your previous data is unchanged."
            return false
        }
    }

    @discardableResult
    func checkpointSession(_ session: ActiveSession) -> Bool {
        guard canSaveJournal else {
            errorMessage = "Your original data is preserved. Saving is unavailable until it can be recovered."
            return false
        }
        guard state.activeSession == nil || state.activeSession?.id == session.id,
              !state.workouts.contains(where: { $0.id == session.id }) else { return false }
        do {
            try writeSessionFile(session)
            state.activeSession = session
            return true
        } catch {
            errorMessage = "Your workout checkpoint could not be saved. Keep EleRun open and try again."
            return false
        }
    }

    private func quarantineUnreadableSessionFile() throws {
        guard preservesUnreadableSessionFile else { return }
        let directory = activeSessionURL.deletingLastPathComponent()
        let date = Date.now.ISO8601Format().replacingOccurrences(of: ":", with: "-")
        let name = "active-session-unreadable-\(date)"
        var destination = directory.appendingPathComponent("\(name).json")
        var suffix = 0
        while FileManager.default.fileExists(atPath: destination.path) {
            suffix += 1
            destination = directory.appendingPathComponent("\(name)-\(suffix).json")
        }
        // A same-directory move retains the original bytes and file protection.
        try FileManager.default.moveItem(at: activeSessionURL, to: destination)
        preservesUnreadableSessionFile = false
    }

    private func writeSessionFile(_ session: ActiveSession) throws {
        try quarantineUnreadableSessionFile()
        try FileManager.default.createDirectory(at: activeSessionURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(session)
        try data.write(to: activeSessionURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    private func removeSessionFile() throws {
        guard !preservesUnreadableSessionFile else { return }
        if FileManager.default.fileExists(atPath: activeSessionURL.path) {
            try FileManager.default.removeItem(at: activeSessionURL)
        }
    }

    @discardableResult
    func saveProfile(_ profile: RunnerProfile, startFresh: Bool, ageWasEdited: Bool = false,
                     startingWorkout: WorkoutKind? = nil) -> Bool {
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
            next.healthSnapshot = state.healthSnapshot
            next.preferences?.healthPreferredFields?.removeAll { $0 == HealthBirthDate.preferenceKey }
            if let startingWorkout {
                var initialPreferences = next.preferences ?? RunnerPreferences()
                initialPreferences.preferredWorkout = startingWorkout
                next.preferences = initialPreferences
            }
            next.runnerVault = RunnerVault()
        }
        guard commit(next) else { return false }
        if startFresh { runtime.stop() }
        return true
    }

    @discardableResult
    func saveWorkout(_ workout: WorkoutRecord, endingSession: Bool = false) -> Bool {
        let isNew = !state.workouts.contains { $0.id == workout.id }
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
        if isNew { noteCompletedActivity() }
        Task { await refreshWorkoutHeartRate(workout.id) }
        return true
    }

    /// Re-read only the heart-rate fields on the latest record after the Health await.
    /// Never re-enter saveWorkout: this is not a new workout, edit or reward event.
    func refreshWorkoutHeartRate(_ id: UUID, recentOnly: Bool = true) async {
        guard canSaveJournal, !state.isDemo, preferences.healthRequested == true,
              health.isAvailable, !checkingWorkoutHeartRate.contains(id),
              let capture = state.workouts.first(where: { $0.id == id })?.capture,
              let window = WorkoutHeartRateWindow(capture),
              !recentOnly || window.isRecent() else { return }
        checkingWorkoutHeartRate.insert(id)
        defer { checkingWorkoutHeartRate.remove(id) }
        guard let samples = await health.workoutHeartRate(start: window.start, end: window.end, pauses: window.pauses),
              !Task.isCancelled, canSaveJournal, !state.isDemo, preferences.healthRequested == true,
              let index = state.workouts.firstIndex(where: { $0.id == id }),
              let latest = state.workouts[index].capture,
              WorkoutHeartRateWindow(latest) == window else { return }
        let merged = WorkoutHeartRate.merging(samples, into: latest)
        guard merged.heartRate != latest.heartRate || merged.heartRateSource != latest.heartRateSource else { return }
        var next = state
        next.workouts[index].capture = merged
        _ = commit(next)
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
        let isNewTest = result.fieldTest != nil && !state.fitnessResults.contains { $0.id == result.id }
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
        guard commit(next) else { return false }
        if isNewTest { noteCompletedActivity() }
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
        vault.body = proposed.body
        vault.celebratedThemes = Array(Set((current.celebratedThemes ?? []) + (proposed.celebratedThemes ?? []).filter { id in
            AppColorway.all.contains { $0.id == id && current.owns($0) }
        })).sorted()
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
        guard commit(next), checkpointSession(session) else { return false }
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
        guard checkpointSession(session) else { return }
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
        guard checkpointSession(session) else { return }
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
        guard checkpointSession(session) else { return }
        runtime.pauseChanged(session, manual: !automatic)
    }

    func pauseSession() {
        setSessionPaused(true, automatic: false)
    }

    @discardableResult
    func discardSession() -> Bool {
        guard canSaveJournal else {
            errorMessage = "Your original data is preserved. The workout could not be discarded."
            return false
        }
        // Clear a legacy journal copy before deleting the independent recovery file.
        if journalHasLegacySession, !commit(state) { return false }
        do {
            try removeSessionFile()
            state.activeSession = nil
            runtime.stop()
            return true
        } catch {
            errorMessage = "Your workout could not be discarded. It is still here; please try again."
            return false
        }
    }

    // MARK: Backup files and starting over

    /// What Export backup file shares: the journal itself, never an active workout.
    /// Nil when the saved journal couldn't be opened, so a blank profile is never exported.
    var exportableState: SavedState? {
        guard canSaveJournal else { return nil }
        var saved = state
        saved.activeSession = nil
        return saved
    }

    private func noteCompletedActivity() {
        guard !state.isDemo else { return }
        let first = (state.workouts.map(\.date) + state.fitnessResults.map(\.date)).min()
        exportRecord.activityCompleted(firstActivity: first)
    }

    /// Replaces this phone's data with a decoded backup after keeping a safety copy of the
    /// current journal file (readable or not). Nothing changes if the copy can't be saved.
    @discardableResult
    func restoreJournal(_ backup: SavedState) -> Bool {
        guard state.activeSession == nil else {
            errorMessage = "Finish or discard your workout before restoring a backup. Nothing was changed."
            return false
        }
        do { try saveSafetyCopy() } catch {
            errorMessage = "EleRun couldn’t save a safety copy of this phone’s data, so nothing was changed."
            NSLog("EleRun restore stopped: safety copy failed.")
            return false
        }
        var next = backup
        next.activeSession = nil
        // Health permission requests belong to this phone, not to the backup.
        let phoneHealth = state.preferences?.healthRequested
        if next.preferences != nil || phoneHealth != nil {
            var preferences = next.preferences ?? RunnerPreferences()
            preferences.healthRequested = phoneHealth
            next.preferences = preferences
        }
        let wasUnreadable = preservesUnreadableFile
        // An unreadable original is now kept in the safety copy, so it may be replaced.
        preservesUnreadableFile = false
        guard commit(next, forceWrite: true) else {
            preservesUnreadableFile = wasUnreadable
            return false
        }
        if wasUnreadable { errorMessage = nil }
        return true
    }

    private func saveSafetyCopy() throws {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        let folder = fileURL.deletingLastPathComponent().appendingPathComponent("Safety copies", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = "journal-before-restore-" + Date.now.ISO8601Format().replacingOccurrences(of: ":", with: "-")
        var destination = folder.appendingPathComponent("\(name).json")
        var suffix = 0
        while FileManager.default.fileExists(atPath: destination.path) {
            suffix += 1
            destination = folder.appendingPathComponent("\(name)-\(suffix).json")
        }
        let data = try Data(contentsOf: fileURL)
        try data.write(to: destination, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    /// Removes everything EleRun keeps in Application Support (journal, workout recovery
    /// and unreadable files, safety copies) and starts again from fresh sample data.
    /// Apple Health data is never touched.
    @discardableResult
    func eraseAllData() -> Bool {
        guard state.activeSession == nil else {
            errorMessage = "Finish or discard your workout before erasing. Nothing was erased."
            return false
        }
        let directory = fileURL.deletingLastPathComponent()
        do {
            if FileManager.default.fileExists(atPath: directory.path) {
                try FileManager.default.removeItem(at: directory)
            }
        } catch {
            errorMessage = "EleRun couldn’t erase all of its data. Please try again."
            NSLog("EleRun erase failed.")
            return false
        }
        runtime.stop()
        preservesUnreadableFile = false
        preservesUnreadableSessionFile = false
        journalHasLegacySession = false
        exportRecord.reset()
        celebration = nil
        errorMessage = nil
        state = Self.sampleState()
        _ = commit(state, forceWrite: true)
        eraseCount += 1
        return true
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
