import Foundation

/// EleRun's files in Application Support/EleRun: the journal (`health-journal-v1.json`), one
/// workout file per saved workout (`workouts/<workout id>`), the workout in progress
/// (`active-session.json`) and safety copies. Store work runs in order on one background queue;
/// every write is an atomic replacement with complete-until-first-unlock file protection.
final class JournalDisk: Sendable {
    let directory: URL
    let journalURL: URL
    let sessionURL: URL
    let workoutsDirectory: URL
    private let safetyCopies: URL
    private let queue = DispatchQueue(label: "app.elerun.files", qos: .userInitiated)

    init(directory: URL) {
        self.directory = directory
        journalURL = directory.appendingPathComponent("health-journal-v1.json")
        sessionURL = directory.appendingPathComponent("active-session.json")
        workoutsDirectory = directory.appendingPathComponent("workouts", isDirectory: true)
        safetyCopies = directory.appendingPathComponent("Safety copies", isDirectory: true)
    }

    /// Runs file work on the background queue, after everything queued before it.
    func run<T: Sendable>(_ work: @escaping @Sendable (JournalDisk) throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            queue.async { continuation.resume(with: Result { try work(self) }) }
        }
    }

    /// Queues file work at once, after everything queued before it, and returns. `done` runs
    /// on the main queue afterwards, in the order the work was queued.
    func enqueue(_ work: @escaping @Sendable (JournalDisk) throws -> Void,
                 done: @escaping @MainActor @Sendable (Error?) -> Void) {
        queue.async {
            let failure: Error?
            do { try work(self); failure = nil } catch { failure = error }
            DispatchQueue.main.async { MainActor.assumeIsolated { done(failure) } }
        }
    }

    /// Runs file work after everything queued before it, while the caller waits. Only for rare
    /// steps that must finish before they return (discarding a workout, a one-time migration).
    func runNow<T>(_ work: (JournalDisk) throws -> T) throws -> T {
        try queue.sync { try work(self) }
    }

    // MARK: Workout in progress

    /// The recovery copy of the workout in progress, in the same JSON format as before.
    func writeSession(_ session: ActiveSession) throws {
        try write(JSONEncoder().encode(session), to: sessionURL)
    }

    func removeSession() throws {
        if FileManager.default.fileExists(atPath: sessionURL.path) {
            try FileManager.default.removeItem(at: sessionURL)
        }
    }

    func seriesURL(_ id: UUID) -> URL { workoutsDirectory.appendingPathComponent(id.uuidString) }

    func write(_ data: Data, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    func readSeries(_ id: UUID) throws -> WorkoutSeries {
        try WorkoutSeries(fileData: Data(contentsOf: seriesURL(id)))
    }

    /// The workouts that have a file on disk.
    func seriesOnDisk() -> Set<UUID> {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: workoutsDirectory.path)) ?? []
        return Set(names.compactMap(UUID.init(uuidString:)))
    }

    /// Workout files first, so the journal never links to one that isn't written yet. A removal
    /// that fails leaves a file no journal links to, which the next launch removes.
    func perform(_ job: JournalWriteJob) throws {
        for (id, series) in job.series { try write(series.fileData(), to: seriesURL(id)) }
        if let journal = job.journal { try write(JSONEncoder().encode(journal), to: journalURL) }
        let linked = job.journal?.workouts.filter { $0.capture?.series != nil }.map(\.id) ?? []
        removeSeries(job.removals.subtracting(linked).filter { job.series[$0] == nil })
    }

    func removeSeries(_ ids: some Sequence<UUID>) {
        for id in ids { try? FileManager.default.removeItem(at: seriesURL(id)) }
    }

    // MARK: Safety copies

    private var migrationCopyURL: URL { safetyCopies.appendingPathComponent("journal-before-workout-files.json") }

    /// The journal as it was before its points and readings moved into workout files. Kept
    /// until the next launch that opens the new journal.
    func saveMigrationSafetyCopy() throws {
        let data = try Data(contentsOf: journalURL)
        try write(data, to: migrationCopyURL)
    }

    func removeMigrationSafetyCopy() {
        try? FileManager.default.removeItem(at: migrationCopyURL)
    }

    /// Before a restore: this phone's journal file (readable or not) and its workout files, as
    /// `journal-before-restore-<date>.json` and `workouts-before-restore-<date>`.
    func saveRestoreSafetyCopy(at date: Date) throws {
        let fileManager = FileManager.default
        let hasJournal = fileManager.fileExists(atPath: journalURL.path)
        let hasWorkouts = !seriesOnDisk().isEmpty
        guard hasJournal || hasWorkouts else { return }
        try fileManager.createDirectory(at: safetyCopies, withIntermediateDirectories: true)
        let stamp = date.ISO8601Format().replacingOccurrences(of: ":", with: "-")
        var suffix = ""
        var number = 0
        func journalCopy() -> URL { safetyCopies.appendingPathComponent("journal-before-restore-\(stamp)\(suffix).json") }
        func workoutsCopy() -> URL { safetyCopies.appendingPathComponent("workouts-before-restore-\(stamp)\(suffix)", isDirectory: true) }
        while fileManager.fileExists(atPath: journalCopy().path) || fileManager.fileExists(atPath: workoutsCopy().path) {
            number += 1
            suffix = "-\(number)"
        }
        if hasJournal { try write(Data(contentsOf: journalURL), to: journalCopy()) }
        // A copy on the same volume shares storage until either side changes.
        if hasWorkouts { try fileManager.copyItem(at: workoutsDirectory, to: workoutsCopy()) }
    }

    /// Erase all data: the whole EleRun folder.
    func removeEverything() throws {
        if FileManager.default.fileExists(atPath: directory.path) {
            try FileManager.default.removeItem(at: directory)
        }
    }
}

/// One background save: workout files to write, then the journal, then workout files to remove.
struct JournalWriteJob: Sendable {
    var journal: SavedState?
    var series: [UUID: WorkoutSeries] = [:]
    var removals: Set<UUID> = []
}
