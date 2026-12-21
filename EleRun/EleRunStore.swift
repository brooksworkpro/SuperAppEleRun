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
    /// The runner vault and activity for the current state (`RunnerCache`); rebuilt on change.
    @ObservationIgnored var runnerCache: RunnerCache?
    @ObservationIgnored private var expeditionCache: [ExpeditionMeasure: (version: Int, date: Date, value: ExpeditionProgress)] = [:]
    /// The Watch and the elevation chart always read measured metres.
    var expeditions: ExpeditionProgress { expedition(.elevation) }

    var preferredExpedition: ExpeditionMeasure {
        preferences.expeditionMeasure ?? (expeditions.climbs > 0 ? .elevation : .time)
    }

    func finishMeasure(for workout: WorkoutRecord) -> ExpeditionMeasure {
        ExpeditionProgress.gain(from: workout) == nil ? .time : preferredExpedition
    }

    func expedition(_ measure: ExpeditionMeasure) -> ExpeditionProgress {
        if let cache = expeditionCache[measure], cache.version == planVersion, cache.date == currentDate {
            return cache.value
        }
        let progress = ExpeditionProgress(workouts: state.workouts, now: .now, isDemo: state.isDemo, measure: measure)
        expeditionCache[measure] = (planVersion, currentDate, progress)
        return progress
    }
    var errorMessage: String?
    var celebration: String?
    /// Increments after Erase all data so the root view can reopen the first-run welcome.
    private(set) var eraseCount = 0
    let exportRecord = DataExportRecord()
    let checkSkips = CheckSkipRecord()
    let reminders = ReminderSettings()
    @ObservationIgnored let widgetFile = WidgetFile()
    /// Counts changes to the saved data and starting or ending a workout, never the
    /// checkpoints of a workout in progress; reminders and the widget follow it (`refreshUpcoming`).
    private(set) var planVersion = 0
    private(set) var checkingWorkoutHeartRate: Set<UUID> = []
    @ObservationIgnored private let disk: JournalDisk
    @ObservationIgnored private let fileURL: URL
    @ObservationIgnored private let activeSessionURL: URL
    @ObservationIgnored private var preservesUnreadableFile = false
    @ObservationIgnored private var preservesUnreadableSessionFile = false
    @ObservationIgnored private var journalHasLegacySession = false
    var canSaveJournal: Bool { !preservesUnreadableFile }

    // Background saving. Each journal change counts up; the newest state is written in order on
    // the file queue, coalescing changes made while a write is running.
    @ObservationIgnored private var changeCount = 0
    @ObservationIgnored private var savedChangeCount = 0
    @ObservationIgnored private var isWriting = false
    @ObservationIgnored private var saveFailed = false
    @ObservationIgnored private var retryScheduled = false
    @ObservationIgnored private var removesSessionFileWhenSaved = false
    @ObservationIgnored private var saveWaiters: [CheckedContinuation<Void, Never>] = []
    // The workout in progress is written on the same file queue. A checkpoint made while one is
    // being written waits, and a newer one replaces it, so only the latest is written next.
    @ObservationIgnored private var isWritingCheckpoint = false
    @ObservationIgnored private var unwrittenCheckpoint: ActiveSession?
    /// True unless a journal from before workout files couldn't be moved over this launch. It
    /// then keeps its old format, points and readings inside, and the next launch tries again.
    @ObservationIgnored private var usesWorkoutFiles = true
    @ObservationIgnored private var unwrittenSeries: [UUID: PendingSeries] = [:]
    @ObservationIgnored private var unremovedSeries: [UUID: Int] = [:]
    @ObservationIgnored private var openedSeries: [UUID: WorkoutSeries] = [:]
    @ObservationIgnored private var openedOrder: [UUID] = []
    @ObservationIgnored private var reportedUnreadableSeries: Set<UUID> = []
    private struct PendingSeries {
        var series: WorkoutSeries
        var change: Int
    }
    /// True while a change hasn't reached the disk yet.
    var hasUnsavedChanges: Bool { isWriting || savedChangeCount < changeCount }
    /// True while a journal change or a workout checkpoint hasn't reached the disk yet.
    var hasPendingWrites: Bool { hasUnsavedChanges || isWritingCheckpoint }

    init() {
        let directory = URL.applicationSupportDirectory.appendingPathComponent("EleRun", isDirectory: true)
        let disk = JournalDisk(directory: directory)
        self.disk = disk
        fileURL = disk.journalURL
        activeSessionURL = disk.sessionURL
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
        if hasJournal { prepareWorkoutFiles() }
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
    /// This week, Monday to Sunday, everywhere the app says "this week".
    var weekInterval: DateInterval { MondayWeek.containing(.now) }
    var weekActivityDays: [Date] {
        let monday = weekInterval.start
        return (0..<7).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: monday) }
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
        state.latestCheckIn(in: weekInterval)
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

    /// Accepts a change and saves it in the background. A change that can't be stored (a value
    /// JSON can't hold, an unreadable workout file it would replace) is refused here, as before.
    @discardableResult
    func commit(_ next: SavedState, forceWrite: Bool = false) -> Bool {
        guard canSaveJournal else {
            errorMessage = "Your original data is preserved. Saving is unavailable until it can be recovered."
            return false
        }
        do {
            var saved = Self.normalized(next)
            var newSeries: [UUID: WorkoutSeries] = [:]
            try moveSeriesToFiles(&saved, newSeries: &newSeries)
            // Migrate legacy recovery data before removing its only journal copy.
            if journalHasLegacySession, let session = saved.activeSession { try writeSessionFileNow(session) }
            var diskState = saved
            diskState.activeSession = nil
            var previous = state
            previous.activeSession = nil
            let changed = forceWrite || journalHasLegacySession || !newSeries.isEmpty || diskState != previous
                || !FileManager.default.fileExists(atPath: fileURL.path)
            if changed { try Self.checkEncodable(diskState, comparedWith: previous) }
            let removed = previous.linkedSeries.subtracting(diskState.linkedSeries)
            state = saved
            journalHasLegacySession = false
            planVersion += 1
            if changed {
                changeCount += 1
                for id in removed {
                    unremovedSeries[id] = changeCount
                    unwrittenSeries[id] = nil
                    forgetSeries(id)
                }
                for (id, series) in newSeries {
                    unwrittenSeries[id] = PendingSeries(series: series, change: changeCount)
                    unremovedSeries[id] = nil
                    rememberSeries(id, series)
                }
                startSaving()
            }
            // A finished workout is durable before its recovery copy is removed.
            if saved.activeSession == nil {
                if hasUnsavedChanges { removesSessionFileWhenSaved = true } else { removeSessionFileReporting() }
            }
            return true
        } catch {
            errorMessage = "Your changes could not be saved. Please try again; your previous data is unchanged."
            return false
        }
    }

    private static func normalized(_ next: SavedState) -> SavedState {
        var saved = next
        // Also covers older backups restored after launch. Never replace old data.
        if saved.profile.ageSetAt == nil { saved.profile.ageSetAt = .now }
        saved.runnerVault = RunnerVault.synchronized(next)
        if let name = saved.preferences?.appTheme,
           let theme = AppColorway.all.first(where: { $0.id == name }),
           saved.runnerVault?.owns(theme) != true {
            saved.preferences?.appTheme = "Ember"
        }
        return saved
    }

    /// The background write encodes the whole journal; encoding what changed here first keeps a
    /// value JSON can't hold (such as a non-finite number) from being accepted at all.
    private static func checkEncodable(_ next: SavedState, comparedWith previous: SavedState) throws {
        let encoder = JSONEncoder()
        func check<Item: Encodable & Identifiable & Equatable>(_ items: [Item], _ before: [Item]) throws where Item.ID == UUID {
            let old = Dictionary(before.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            for item in items where old[item.id] != item { _ = try encoder.encode(item) }
        }
        try check(next.workouts, previous.workouts)
        try check(next.fitnessResults, previous.fitnessResults)
        try check(next.checkIns, previous.checkIns)
        if next.profile != previous.profile { _ = try encoder.encode(next.profile) }
        if next.preferences != previous.preferences { _ = try encoder.encode(next.preferences) }
        if next.runnerVault != previous.runnerVault { _ = try encoder.encode(next.runnerVault) }
        if next.healthSnapshot != previous.healthSnapshot { _ = try encoder.encode(next.healthSnapshot) }
        if next.fitnessJourney != previous.fitnessJourney { _ = try encoder.encode(next.fitnessJourney) }
    }

    // MARK: Background saving

    private func startSaving() {
        guard !isWriting else { return }
        guard savedChangeCount < changeCount else { resumeSaveWaiters(); return }
        isWriting = true
        let change = changeCount
        var journal = state
        journal.activeSession = nil
        let job = JournalWriteJob(journal: journal, series: unwrittenSeries.mapValues(\.series),
                                  removals: Set(unremovedSeries.keys))
        let written = unwrittenSeries.mapValues(\.change)
        let removed = unremovedSeries
        Task {
            do {
                try await disk.run { try $0.perform(job) }
                finishSaving(change: change, written: written, removed: removed, failure: nil)
            } catch {
                finishSaving(change: change, written: written, removed: removed, failure: error)
            }
        }
    }

    private func finishSaving(change: Int, written: [UUID: Int], removed: [UUID: Int], failure: Error?) {
        isWriting = false
        if let failure {
            NSLog("EleRun couldn’t save its journal: \(failure.localizedDescription)")
            if !saveFailed {
                saveFailed = true
                errorMessage = "Your latest changes couldn’t be saved yet. EleRun will keep trying."
            }
            scheduleSaveRetry()
            resumeSaveWaiters()
            return
        }
        saveFailed = false
        savedChangeCount = max(savedChangeCount, change)
        for (id, change) in written where unwrittenSeries[id]?.change == change { unwrittenSeries[id] = nil }
        for (id, change) in removed where unremovedSeries[id] == change { unremovedSeries[id] = nil }
        if savedChangeCount < changeCount {
            startSaving()
            return
        }
        if removesSessionFileWhenSaved {
            removesSessionFileWhenSaved = false
            if state.activeSession == nil { removeSessionFileReporting() }
        }
        resumeSaveWaiters()
    }

    private func scheduleSaveRetry() {
        guard !retryScheduled else { return }
        retryScheduled = true
        Task {
            try? await Task.sleep(for: .seconds(5))
            retryScheduled = false
            startSaving()
        }
    }

    private func resumeSaveWaiters() {
        let waiters = saveWaiters
        saveWaiters = []
        waiters.forEach { $0.resume() }
    }

    /// Waits until every change and workout checkpoint so far is on disk. False if saving the
    /// journal is failing.
    @discardableResult
    func waitUntilSaved() async -> Bool {
        if !isWriting && savedChangeCount < changeCount { startSaving() }
        while isWriting || isWritingCheckpoint {
            await withCheckedContinuation { saveWaiters.append($0) }
        }
        return savedChangeCount == changeCount
    }

    /// When EleRun returns to the foreground: try a failed save again now.
    func retrySavingIfNeeded() {
        if saveFailed { startSaving() }
    }

    /// Queues removing the recovery file once no workout is in progress, after any checkpoint
    /// already being written, and drops a checkpoint still waiting to be written.
    private func removeSessionFileReporting() {
        unwrittenCheckpoint = nil
        guard !preservesUnreadableSessionFile else { return }
        disk.enqueue({ try $0.removeSession() }) { [self] failure in
            guard failure != nil else { return }
            errorMessage = "Your data is saved, but the old workout recovery file couldn’t be removed."
            NSLog("EleRun saved journal; workout checkpoint cleanup failed.")
        }
    }

    // MARK: Workout files

    /// The workout's capture with every point and heart rate reading, opening its workout file
    /// when needed. Nil when there's no capture or its workout file can't be read; screens then
    /// show the journal's summary.
    func fullCapture(of workout: WorkoutRecord) -> WorkoutCapture? {
        guard var capture = workout.capture else { return nil }
        guard capture.series != nil, !capture.hasInlineSeries else { return capture }
        guard let series = openSeries(workout.id) else { return nil }
        capture.points = series.points
        capture.heartRate = series.heartRate
        return capture
    }

    /// The record with its full capture, for Apple Health export.
    func recordWithSeries(_ workout: WorkoutRecord) -> WorkoutRecord {
        var record = workout
        if let capture = fullCapture(of: workout) { record.capture = capture }
        return record
    }

    private func openSeries(_ id: UUID) -> WorkoutSeries? {
        if let pending = unwrittenSeries[id] { return pending.series }
        if let opened = openedSeries[id] {
            rememberSeries(id, opened)
            return opened
        }
        do {
            let series = try disk.readSeries(id)
            rememberSeries(id, series)
            return series
        } catch {
            if reportedUnreadableSeries.insert(id).inserted {
                NSLog("EleRun couldn’t open a workout file; its summary is still shown.")
            }
            return nil
        }
    }

    /// A few recently opened workout files stay in memory.
    private func rememberSeries(_ id: UUID, _ series: WorkoutSeries) {
        openedSeries[id] = series
        openedOrder.removeAll { $0 == id }
        openedOrder.append(id)
        while openedOrder.count > 6 { openedSeries[openedOrder.removeFirst()] = nil }
    }

    private func forgetSeries(_ id: UUID) {
        openedSeries[id] = nil
        openedOrder.removeAll { $0 == id }
    }

    private func forgetAllSeries() {
        openedSeries = [:]
        openedOrder = []
        unwrittenSeries = [:]
        unremovedSeries = [:]
        reportedUnreadableSeries = []
    }

    /// Moves points and readings held in workout records into workout files, leaving the summary
    /// and link in the journal. New workouts get summaries from their points as recorded; a saved
    /// workout whose points are unchanged keeps them, and only its heart rate summary follows new
    /// readings. A saved workout file is replaced only after it was read, never while unreadable.
    private func moveSeriesToFiles(_ saved: inout SavedState, newSeries: inout [UUID: WorkoutSeries]) throws {
        let previous = Dictionary(state.workouts.map { ($0.id, $0.capture) }, uniquingKeysWith: { first, _ in first })
        for index in saved.workouts.indices {
            guard var capture = saved.workouts[index].capture else { continue }
            let id = saved.workouts[index].id
            if capture.series == nil, let prior = previous[id] ?? nil, let info = prior.series,
               prior.startedAt == capture.startedAt, prior.mode == capture.mode {
                // The same recording, passed back without its link: keep it.
                capture.series = info
            }
            // While the old format is kept, only workouts that already have a file use one.
            guard capture.hasInlineSeries, usesWorkoutFiles || capture.series != nil else {
                saved.workouts[index].capture = capture
                continue
            }
            let series = try WorkoutSeries(points: capture.points, heartRate: capture.heartRate).rounded()
            if let info = capture.series {
                guard let current = openSeries(id) else { throw WorkoutSeriesError.unreadable }
                if current != series {
                    capture.series = current.points == series.points
                        ? info.withHeartRate(of: capture, series: series)
                        : WorkoutSeriesInfo(recorded: capture, series: series)
                    newSeries[id] = series
                }
            } else {
                capture.series = WorkoutSeriesInfo(recorded: capture, series: series)
                newSeries[id] = series
            }
            capture.points = []
            capture.heartRate = []
            saved.workouts[index].capture = capture
        }
    }

    /// At launch, once the journal opened: move points and readings still inside it into workout
    /// files; otherwise this launch opened the new journal, so the pre-update safety copy goes.
    /// Then relink files an older EleRun unlinked, and remove files no workout uses.
    private func prepareWorkoutFiles() {
        if state.workouts.contains(where: { $0.capture?.hasInlineSeries == true }) {
            migrateToWorkoutFiles()
        } else {
            disk.removeMigrationSafetyCopy()
        }
        let onDisk = disk.seriesOnDisk()
        guard !onDisk.isEmpty else { return }
        relinkWorkoutFiles(onDisk)
        let leftovers = onDisk.subtracting(state.workouts.map(\.id))
        if !leftovers.isEmpty { Task { [disk] in _ = try? await disk.run { $0.removeSeries(leftovers) } } }
    }

    /// Moves every workout's points and readings into its own workout file. Each file must decode
    /// to the same counts and distances, and the plan for each of the past 30 days and every
    /// workout's hill-adjusted load must come out the same from the new journal. Only then is the
    /// old journal copied to Safety copies and replaced. If anything fails, the old format stays
    /// for this launch and the next launch tries again.
    private func migrateToWorkoutFiles() {
        do {
            let (migrated, files) = try Self.movedToWorkoutFiles(state)
            for file in files {
                try disk.write(file.data, to: disk.seriesURL(file.id))
                guard try disk.readSeries(file.id) == file.series else { throw WorkoutSeriesError.unreadable }
            }
            try disk.saveMigrationSafetyCopy()
            if journalHasLegacySession, let session = migrated.activeSession { try writeSessionFileNow(session) }
            var journal = migrated
            journal.activeSession = nil
            try disk.write(JSONEncoder().encode(journal), to: fileURL)
            journalHasLegacySession = false
            state = migrated
            NSLog("EleRun moved \(files.count) workouts’ points and heart rate readings into workout files.")
        } catch {
            usesWorkoutFiles = false
            NSLog("EleRun kept its journal format this launch (\(error)); it will try again next launch.")
        }
    }

    struct MovedSeries {
        let id: UUID
        let series: WorkoutSeries
        let data: Data
    }

    /// The journal with its points and readings moved out, and the checked workout files.
    static func movedToWorkoutFiles(_ original: SavedState) throws -> (SavedState, [MovedSeries]) {
        var migrated = original
        var files: [MovedSeries] = []
        for index in migrated.workouts.indices {
            guard var capture = migrated.workouts[index].capture, capture.hasInlineSeries else { continue }
            let series = try WorkoutSeries(points: capture.points, heartRate: capture.heartRate).rounded()
            let data = try series.fileData()
            guard try WorkoutSeries(fileData: data) == series, series.matches(capture) else {
                throw WorkoutSeriesError.unreadable
            }
            capture.series = WorkoutSeriesInfo(recorded: capture, series: series)
            capture.points = []
            capture.heartRate = []
            migrated.workouts[index].capture = capture
            files.append(MovedSeries(id: migrated.workouts[index].id, series: series, data: data))
        }
        guard sameTraining(original, migrated) else { throw WorkoutSeriesError.invalidValue }
        return (migrated, files)
    }

    /// The plan (each workout kind, each of the past 30 days) and every workout's hill-adjusted
    /// load, from the journal's summaries, must match what the recorded points give.
    static func sameTraining(_ before: SavedState, _ after: SavedState) -> Bool {
        guard before.workouts.map(\.terrainLoadKM) == after.workouts.map(\.terrainLoadKM) else { return false }
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        for offset in 0..<30 {
            guard let day = calendar.date(byAdding: .day, value: -offset, to: today),
                  let midday = calendar.date(bySettingHour: 12, minute: 0, second: 0, of: day) else { return false }
            for kind in [nil, WorkoutKind.walkRun, .walk] {
                guard TrainingEngine.plan(state: before, at: midday, kind: kind)
                        == TrainingEngine.plan(state: after, at: midday, kind: kind) else { return false }
            }
        }
        return true
    }

    /// An older EleRun (such as an earlier TestFlight build) may have saved the journal without
    /// its workout file links. A file named by such a workout's ID is linked again.
    private func relinkWorkoutFiles(_ onDisk: Set<UUID>) {
        var next = state
        var relinked = false
        for index in next.workouts.indices {
            let id = next.workouts[index].id
            guard onDisk.contains(id), var capture = next.workouts[index].capture,
                  capture.series == nil, !capture.hasInlineSeries,
                  let series = try? disk.readSeries(id) else { continue }
            capture.points = series.points
            capture.heartRate = series.heartRate
            capture.series = WorkoutSeriesInfo(recorded: capture, series: series)
            capture.points = []
            capture.heartRate = []
            next.workouts[index].capture = capture
            rememberSeries(id, series)
            relinked = true
        }
        if relinked { commit(next) }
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
            try quarantineUnreadableSessionFile()
        } catch {
            errorMessage = "Your workout checkpoint could not be saved. Keep EleRun open and try again."
            return false
        }
        let begins = state.activeSession == nil
        state.activeSession = session
        if begins { planVersion += 1 }
        unwrittenCheckpoint = session
        writeCheckpoint()
        return true
    }

    /// Encodes and writes the latest checkpoint on the file queue. A failed write is reported
    /// to the workout screen, which checkpoints again on its next update.
    private func writeCheckpoint() {
        guard !isWritingCheckpoint, let session = unwrittenCheckpoint else { return }
        unwrittenCheckpoint = nil
        isWritingCheckpoint = true
        disk.enqueue({ try $0.writeSession(session) }) { [self] failure in
            isWritingCheckpoint = false
            if let failure {
                NSLog("EleRun couldn’t write a workout checkpoint: \(failure.localizedDescription)")
                errorMessage = "Your workout checkpoint could not be saved. Keep EleRun open and try again."
                runtime.checkpointNotWritten(session.id)
            }
            writeCheckpoint()
            if !isWritingCheckpoint { resumeSaveWaiters() }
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

    /// Writes the recovery file before returning, after any checkpoint already queued. Only for
    /// moving a workout in progress out of an older journal, before its journal copy is removed.
    private func writeSessionFileNow(_ session: ActiveSession) throws {
        try quarantineUnreadableSessionFile()
        try disk.runNow { try $0.writeSession(session) }
    }

    /// Removes the recovery file before returning, after any checkpoint already queued, then
    /// drops a checkpoint still waiting to be written.
    private func removeSessionFileNow() throws {
        if !preservesUnreadableSessionFile { try disk.runNow { try $0.removeSession() } }
        unwrittenCheckpoint = nil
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
            var initialPreferences = state.preferences ?? RunnerPreferences()
            initialPreferences.expeditionMeasure = .time
            initialPreferences.healthPreferredFields?.removeAll { $0 == HealthBirthDate.preferenceKey }
            if let startingWorkout { initialPreferences.preferredWorkout = startingWorkout }
            next.preferences = initialPreferences
            next.healthSnapshot = state.healthSnapshot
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
              // Live readings that cover the workout need no lookup.
              LiveHeartRate.needsHealthLookup(capture),
              let window = WorkoutHeartRateWindow(capture),
              !recentOnly || window.isRecent() else { return }
        checkingWorkoutHeartRate.insert(id)
        defer { checkingWorkoutHeartRate.remove(id) }
        guard let samples = await health.workoutHeartRate(start: window.start, end: window.end, pauses: window.pauses),
              !Task.isCancelled, canSaveJournal, !state.isDemo, preferences.healthRequested == true,
              let index = state.workouts.firstIndex(where: { $0.id == id }),
              let latest = state.workouts[index].capture,
              WorkoutHeartRateWindow(latest) == window,
              // Saved readings live in the workout file; skip if it can't be read.
              let full = fullCapture(of: state.workouts[index]) else { return }
        let merged = WorkoutHeartRate.merging(samples, into: full)
        guard merged.heartRate != full.heartRate || merged.heartRateSource != full.heartRateSource else { return }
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
        next.saveCheckIn(checkIn)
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

    func setSessionFocus(_ focus: CoachFocus) {
        updateSessionCoaching { $0.focus = focus }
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
        guard var session = state.activeSession, paused || !safetyHold,
              session.changePause(paused, automatic: automatic, at: .now) else { return }
        session.capture = runtime.capture ?? session.capture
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
            try removeSessionFileNow()
            state.activeSession = nil
            planVersion += 1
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

    /// Writes “EleRun Backup yyyy-MM-dd.elerun” to a temporary folder for the share sheet: the
    /// journal as saved plus every workout file, never an active workout.
    func exportBackup() async throws -> URL {
        guard let journal = exportableState else { throw BackupArchive.ExportProblem.unreadableJournal }
        await waitUntilSaved()
        // If saving is failing, files not yet written come from memory.
        let pending = unwrittenSeries.mapValues(\.series)
        let linked = journal.linkedSeries
        return try await disk.run { disk in
            var files: [UUID: Data] = [:]
            for id in linked {
                if let series = pending[id] { files[id] = try series.fileData() }
                else if let data = try? Data(contentsOf: disk.seriesURL(id)) { files[id] = data }
            }
            let archive = try BackupArchive.data(journal: journal, workoutFiles: files)
            return try JournalFile.writeTemporaryExport(archive, named: BackupArchive.name())
        }
    }

    /// Replaces this phone's data with a checked backup after keeping a safety copy of the
    /// current journal file (readable or not) and workout files. Nothing changes if the copy
    /// can't be saved. A backup from EleRun 1.1 gets its workout files here.
    func restoreBackup(_ backup: RestorableBackup) async -> Bool {
        guard state.activeSession == nil else {
            errorMessage = "Finish or discard your workout before restoring a backup. Nothing was changed."
            return false
        }
        var next = backup.state
        next.activeSession = nil
        // Health permission requests belong to this phone, not to the backup.
        let phoneHealth = state.preferences?.healthRequested
        if next.preferences != nil || phoneHealth != nil {
            var preferences = next.preferences ?? RunnerPreferences()
            preferences.healthRequested = phoneHealth
            next.preferences = preferences
        }
        next = Self.normalized(next)
        var newSeries: [UUID: WorkoutSeries] = [:]
        do {
            for index in next.workouts.indices {
                guard var capture = next.workouts[index].capture, capture.hasInlineSeries else { continue }
                let series = try WorkoutSeries(points: capture.points, heartRate: capture.heartRate).rounded()
                capture.series = WorkoutSeriesInfo(recorded: capture, series: series)
                capture.points = []
                capture.heartRate = []
                next.workouts[index].capture = capture
                newSeries[next.workouts[index].id] = series
            }
        } catch {
            errorMessage = JournalFile.ReadError.unreadable.localizedDescription
            return false
        }
        await waitUntilSaved()
        // Hold background saving until the restore is done.
        isWriting = true
        defer {
            isWriting = false
            startSaving()
        }
        var restored = next
        restored.activeSession = nil
        let journal = restored
        let converted = newSeries
        let files = backup.workoutFiles.filter { converted[$0.key] == nil }
        let linked = journal.linkedSeries
        do {
            try await disk.run { disk in
                do { try disk.saveRestoreSafetyCopy(at: .now) } catch { throw RestoreProblem.safetyCopy }
                for (id, data) in files where linked.contains(id) { try disk.write(data, to: disk.seriesURL(id)) }
                for (id, series) in converted { try disk.write(series.fileData(), to: disk.seriesURL(id)) }
                try disk.write(JSONEncoder().encode(journal), to: disk.journalURL)
                disk.removeSeries(disk.seriesOnDisk().subtracting(linked))
            }
        } catch RestoreProblem.safetyCopy {
            errorMessage = "EleRun couldn’t save a safety copy of this phone’s data, so nothing was changed."
            NSLog("EleRun restore stopped: safety copy failed.")
            return false
        } catch {
            errorMessage = "Your backup couldn’t be restored. This phone’s data is unchanged."
            NSLog("EleRun restore failed: \(error.localizedDescription)")
            return false
        }
        let wasUnreadable = preservesUnreadableFile
        // An unreadable original is now kept in the safety copy, so it has been replaced.
        preservesUnreadableFile = false
        usesWorkoutFiles = true
        journalHasLegacySession = false
        forgetAllSeries()
        savedChangeCount = changeCount
        saveFailed = false
        state = next
        planVersion += 1
        removeSessionFileReporting()
        if wasUnreadable { errorMessage = nil }
        return true
    }

    private enum RestoreProblem: Error { case safetyCopy }

    /// Removes everything EleRun keeps in Application Support (journal, workout files, workout
    /// recovery and unreadable files, safety copies) and starts again from fresh sample data.
    /// Apple Health data is never touched.
    @discardableResult
    func eraseAllData() async -> Bool {
        guard state.activeSession == nil else {
            errorMessage = "Finish or discard your workout before erasing. Nothing was erased."
            return false
        }
        await waitUntilSaved()
        isWriting = true
        do {
            try await disk.run { try $0.removeEverything() }
        } catch {
            isWriting = false
            errorMessage = "EleRun couldn’t erase all of its data. Please try again."
            NSLog("EleRun erase failed.")
            return false
        }
        isWriting = false
        runtime.stop()
        preservesUnreadableFile = false
        preservesUnreadableSessionFile = false
        journalHasLegacySession = false
        usesWorkoutFiles = true
        forgetAllSeries()
        savedChangeCount = changeCount
        saveFailed = false
        removesSessionFileWhenSaved = false
        exportRecord.reset()
        checkSkips.reset()
        reminders.reset()
        widgetFile.update(nil)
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

extension SavedState {
    func latestCheckIn(in week: DateInterval) -> WeeklyCheckIn? {
        checkIns.filter { $0.date >= week.start && $0.date < week.end }.max { $0.date < $1.date }
    }

    /// Adds a check-in or updates the saved one with the same ID. Other check-ins always stay,
    /// also when two fall in one week (as they can from when the week began on Sunday).
    mutating func saveCheckIn(_ checkIn: WeeklyCheckIn) {
        checkIns.removeAll { $0.id == checkIn.id }
        checkIns.append(checkIn)
    }
}

private extension SavedState {
    /// Workouts whose points and readings are in a workout file.
    var linkedSeries: Set<UUID> {
        Set(workouts.compactMap { $0.capture?.series == nil ? nil : $0.id })
    }
}
