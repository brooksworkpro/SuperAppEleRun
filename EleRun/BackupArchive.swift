import Foundation
import UniformTypeIdentifiers

extension UTType {
    /// “EleRun Backup yyyy-MM-dd.elerun”, declared in the app's Info.plist.
    static let eleRunBackup = UTType(exportedAs: "app.rork.7j5j2p2uu7hr0fcg8wx53.backup", conformingTo: .data)
}

/// A checked backup, ready to restore.
struct RestorableBackup: Sendable {
    var state: SavedState
    /// Workout files from an archive, by workout ID. Older .json backups have none: their points
    /// and readings are inside the journal.
    var workoutFiles: [UUID: Data] = [:]
}

/// One backup file holding the journal and every workout file. Layout, little-endian:
/// "ELERUNBK", UInt16 format, UInt32 entry count; per entry a UInt16 name length, the UTF-8
/// name, a UInt32 data length and the data; last, a CRC-32 of everything before it. Entries:
/// `journal.json` (the journal, compressed like a workout file) and `workouts/<workout id>`
/// (each workout file exactly as saved on the phone).
enum BackupArchive {
    static let magic = Array("ELERUNBK".utf8)
    static let format: UInt16 = 1
    private static let journalMagic = Array("ELJN".utf8)
    private static let journalName = "journal.json"
    private static let workoutFolder = "workouts/"

    enum ExportProblem: Error { case unreadableJournal }

    /// For example “EleRun Backup 2026-12-10.elerun”, using the phone's own calendar date.
    static func name(on date: Date = .now) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd"
        return "EleRun Backup \(formatter.string(from: date)).elerun"
    }

    static func data(journal: SavedState, workoutFiles: [UUID: Data]) throws -> Data {
        var saved = journal
        saved.activeSession = nil
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        var entries = [(journalName, CompressedBlob.encode([UInt8](try encoder.encode(saved)), magic: journalMagic, version: 1))]
        for (id, data) in workoutFiles.sorted(by: { $0.key.uuidString < $1.key.uuidString }) {
            entries.append((workoutFolder + id.uuidString, data))
        }
        var archive = Data(magic)
        archive.appendLittleEndian(format)
        archive.appendLittleEndian(UInt32(entries.count))
        for (name, data) in entries {
            let utf8 = Array(name.utf8)
            archive.appendLittleEndian(UInt16(utf8.count))
            archive.append(contentsOf: utf8)
            archive.appendLittleEndian(UInt32(data.count))
            archive.append(data)
        }
        archive.appendLittleEndian(CRC32.checksum(archive))
        return archive
    }

    /// Checks the whole archive without changing anything: its checksum, the journal (newer
    /// schemas refused), and that every linked workout file opens with the counts its journal
    /// entry expects.
    static func read(_ data: Data) throws -> RestorableBackup {
        typealias Problem = JournalFile.ReadError
        let bytes = [UInt8](data)
        let end = bytes.count - 4
        guard bytes.count >= 18, Array(bytes[0..<8]) == magic else { throw Problem.unreadable }
        let version = bytes.littleEndian(UInt16.self, at: 8)
        guard version >= 1 else { throw Problem.unreadable }
        guard version <= format else { throw Problem.newerVersion }
        guard CRC32.checksum(bytes[0..<end]) == bytes.littleEndian(UInt32.self, at: end) else { throw Problem.unreadable }
        var offset = 14
        var journal: SavedState?
        var files: [UUID: Data] = [:]
        for _ in 0..<bytes.littleEndian(UInt32.self, at: 10) {
            guard offset + 2 <= end else { throw Problem.unreadable }
            let nameLength = Int(bytes.littleEndian(UInt16.self, at: offset))
            offset += 2
            guard offset + nameLength + 4 <= end,
                  let name = String(bytes: bytes[offset..<offset + nameLength], encoding: .utf8) else { throw Problem.unreadable }
            offset += nameLength
            let length = Int(bytes.littleEndian(UInt32.self, at: offset))
            offset += 4
            guard offset + length <= end else { throw Problem.unreadable }
            let entry = Data(bytes[offset..<offset + length])
            offset += length
            if name == journalName, journal == nil {
                journal = try JournalFile.read(Data(try opened { try CompressedBlob.decode(entry, magic: journalMagic, version: 1) }))
            } else if name.hasPrefix(workoutFolder), let id = UUID(uuidString: String(name.dropFirst(workoutFolder.count))),
                      files[id] == nil {
                files[id] = entry
            } else { throw Problem.unreadable }
        }
        guard offset == end, let journal else { throw Problem.unreadable }
        let linked = Dictionary(journal.workouts.compactMap { workout in workout.capture?.series.map { (workout.id, $0) } },
                                uniquingKeysWith: { first, _ in first })
        for (id, data) in files {
            guard let info = linked[id] else { files[id] = nil; continue }
            let series = try opened { try WorkoutSeries(fileData: data) }
            guard series.points.count == info.points, series.heartRate.count == info.heartRates else { throw Problem.unreadable }
        }
        return RestorableBackup(state: journal, workoutFiles: files)
    }

    private static func opened<T>(_ work: () throws -> T) throws -> T {
        do { return try work() }
        catch WorkoutSeriesError.newerFormat { throw JournalFile.ReadError.newerVersion }
        catch { throw JournalFile.ReadError.unreadable }
    }
}
