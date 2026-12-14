import Foundation
import Observation

/// Backup files: Export writes a `BackupArchive` (“EleRun Backup yyyy-MM-dd.elerun”) with the
/// journal and every workout file. Restore reads those, and also the plain journal .json files
/// that EleRun 1.1 exported (their points and readings are inside the journal).
enum JournalFile {
    /// The newest journal schema this version of EleRun can open.
    static let supportedSchema = 1

    enum ReadError: LocalizedError {
        case unreadable, newerVersion, inaccessible
        var errorDescription: String? {
            switch self {
            case .unreadable: "This file isn’t an EleRun backup, or it’s damaged. Nothing on this phone was changed."
            case .newerVersion: "This backup was made by a newer version of EleRun. Update EleRun, then try again. Nothing on this phone was changed."
            case .inaccessible: "EleRun couldn’t open this file. Nothing on this phone was changed."
            }
        }
    }

    /// Writes a temporary file for the share sheet. Earlier temporary exports are removed
    /// first so copies of health data don't linger in the app's temporary folder.
    static func writeTemporaryExport(_ data: Data, named name: String) throws -> URL {
        let folder = exportFolder
        removeTemporaryExports()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(name)
        try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        return url
    }

    static func removeTemporaryExports() {
        try? FileManager.default.removeItem(at: exportFolder)
    }

    private static var exportFolder: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("EleRun Export", isDirectory: true)
    }

    /// Decodes a backup without changing anything. Newer schemas are refused before decoding,
    /// because fields this version doesn't know would otherwise be silently dropped.
    static func read(_ data: Data) throws -> SavedState {
        struct Header: Decodable { var schemaVersion: Int? }
        guard let header = try? JSONDecoder().decode(Header.self, from: data) else { throw ReadError.unreadable }
        if let schema = header.schemaVersion, schema > supportedSchema { throw ReadError.newerVersion }
        guard var state = try? JSONDecoder().decode(SavedState.self, from: data) else { throw ReadError.unreadable }
        state.activeSession = nil
        return state
    }

    /// Reads and checks a file chosen in the Files picker, which may sit outside the app's
    /// sandbox: an .elerun archive, or an EleRun 1.1 .json backup.
    static func readBackup(contentsOf url: URL) throws -> RestorableBackup {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else { throw ReadError.inaccessible }
        if data.starts(with: BackupArchive.magic) { return try BackupArchive.read(data) }
        return RestorableBackup(state: try read(data))
    }
}

/// Device-local export history for You › Data and the monthly export reminder.
/// Kept in UserDefaults rather than the journal, so restoring a backup never copies
/// another phone's export date.
@MainActor @Observable
final class DataExportRecord {
    private enum Key {
        static let lastExported = "elerun.lastExported-v1"
        static let reminderShown = "elerun.exportReminderShown-v1"
        static let reminderDue = "elerun.exportReminderDue-v1"
    }
    static let interval: TimeInterval = 30 * 24 * 60 * 60
    @ObservationIgnored private let defaults: UserDefaults
    private(set) var lastExported: Date?
    private(set) var reminderDue: Bool

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        lastExported = defaults.object(forKey: Key.lastExported) as? Date
        reminderDue = defaults.bool(forKey: Key.reminderDue)
    }

    func recordExport(at date: Date = .now) {
        lastExported = date
        defaults.set(date, forKey: Key.lastExported)
        dismissReminder()
    }

    /// After a completed workout or fitness test: remind at most once every 30 days, and only
    /// when the last export (or, if never exported, the first saved activity) is over 30 days old.
    func activityCompleted(firstActivity: Date?, now: Date = .now) {
        guard !reminderDue, let reference = lastExported ?? firstActivity,
              now.timeIntervalSince(reference) > Self.interval else { return }
        if let shown = defaults.object(forKey: Key.reminderShown) as? Date,
           now.timeIntervalSince(shown) < Self.interval { return }
        reminderDue = true
        defaults.set(true, forKey: Key.reminderDue)
        defaults.set(now, forKey: Key.reminderShown)
    }

    func dismissReminder() {
        reminderDue = false
        defaults.removeObject(forKey: Key.reminderDue)
    }

    /// After Erase all data: the history described data that no longer exists here.
    func reset() {
        lastExported = nil
        reminderDue = false
        [Key.lastExported, Key.reminderShown, Key.reminderDue].forEach(defaults.removeObject(forKey:))
    }
}
