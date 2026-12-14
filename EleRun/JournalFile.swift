import Foundation
import Observation

/// A backup file is the journal itself (as saved in Application Support, without any
/// active workout), so every export restores exactly into this or a later app version.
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

    /// For example “EleRun Backup 2026-12-10.json”, using the phone's own calendar date.
    static func name(on date: Date = .now) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd"
        return "EleRun Backup \(formatter.string(from: date)).json"
    }

    static func data(for state: SavedState) throws -> Data {
        var saved = state
        saved.activeSession = nil
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(saved)
    }

    /// Writes a temporary file for the share sheet. Earlier temporary exports are removed
    /// first so copies of health data don't linger in the app's temporary folder.
    static func writeExport(_ state: SavedState, on date: Date = .now) throws -> URL {
        let folder = exportFolder
        removeTemporaryExports()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(name(on: date))
        try data(for: state).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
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

    /// Reads a file chosen in the Files picker, which may sit outside the app's sandbox.
    static func read(contentsOf url: URL) throws -> SavedState {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else { throw ReadError.inaccessible }
        return try read(data)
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
