import Foundation

/// Keeps the journal wire format intact, including optional legacy fields.
indirect enum JournalJSON: Codable, Equatable, Sendable {
    case object([String: JournalJSON]), array([JournalJSON]), string(String)
    case number(Double), bool(Bool), null

    init(from decoder: any Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let v = try? c.decode(Bool.self) { self = .bool(v) }
        else if let v = try? c.decode(Double.self) { self = .number(v) }
        else if let v = try? c.decode(String.self) { self = .string(v) }
        else if let v = try? c.decode([JournalJSON].self) { self = .array(v) }
        else { self = .object(try c.decode([String: JournalJSON].self)) }
    }
    func encode(to encoder: any Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .object(let v): try c.encode(v)
        case .array(let v): try c.encode(v)
        case .string(let v): try c.encode(v)
        case .number(let v): try c.encode(v)
        case .bool(let v): try c.encode(v)
        case .null: try c.encodeNil()
        }
    }
    subscript(_ key: String) -> JournalJSON? {
        guard case .object(let object) = self else { return nil }
        return object[key]
    }
    var recordID: String? {
        guard case .string(let id) = self["id"] else { return nil }
        return id
    }
    static func snapshot(_ state: SavedState) throws -> JournalJSON {
        var transferable = state
        // Active recording and Health permission prompts belong only to this phone.
        transferable.activeSession = nil
        transferable.preferences?.healthRequested = nil
        return try JSONDecoder().decode(Self.self, from: JSONEncoder().encode(transferable))
    }
    var withoutActiveSession: JournalJSON {
        guard case .object(var fields) = self else { return self }
        fields.removeValue(forKey: "activeSession")
        return .object(fields)
    }
    func savedState() throws -> SavedState {
        guard self["schemaVersion"] == .number(1) else { throw BackupError.newerJournal }
        return try JSONDecoder().decode(SavedState.self, from: JSONEncoder().encode(self))
    }
}

struct JournalMerge {
    private(set) var conflicts = Set<String>()
    var preferPhone = true

    mutating func combine(base: JournalJSON?, phone: JournalJSON?, cloud: JournalJSON?, path: String = "") -> JournalJSON? {
        if path == "runnerVault.celebratedThemes" {
            func entries(_ value: JournalJSON?) -> [JournalJSON] {
                if case .array(let entries) = value { return entries }
                return []
            }
            return .array(SetStrings.union(SetStrings.union(entries(base), entries(phone)), entries(cloud)))
        }
        if phone == cloud { return phone }
        if phone == base { return cloud }
        if cloud == base { return phone }
        if path == "healthSnapshot", let phone, let cloud,
           case .number(let localDate) = phone["refreshedAt"], case .number(let remoteDate) = cloud["refreshedAt"] {
            // Imported snapshots are caches, not manual measurements. Use the
            // fresher complete sample instead of splicing its value/source/date.
            return localDate >= remoteDate ? phone : cloud
        }
        if case .object(let local) = phone, case .object(let remote) = cloud {
            let original: [String: JournalJSON]
            if case .object(let b) = base { original = b } else { original = [:] }
            var merged: [String: JournalJSON] = [:]
            for key in Set(local.keys).union(remote.keys).union(original.keys) {
                let next = path.isEmpty ? key : "\(path).\(key)"
                merged[key] = combine(base: original[key], phone: local[key], cloud: remote[key], path: next)
            }
            return .object(merged)
        }
        if case .array(let local) = phone, case .array(let remote) = cloud {
            let old: [JournalJSON]
            if case .array(let a) = base { old = a } else { old = [] }
            if isRecordList(path), (local + remote + old).allSatisfy({ $0.recordID != nil }) {
                return mergeRecords(base: old, phone: local, cloud: remote, path: path)
            }
            if isPermanentOwnership(path) {
                return .array(SetStrings.union(local, remote))
            }
        }
        // A missing record compared with the base is a deletion, not a new item.
        // Concurrent delete/edit and same-field edits require an explicit choice.
        if phone != nil && cloud != nil || base != nil {
            conflicts.insert(path.split(separator: ".").first.map(String.init) ?? "journal")
        }
        if base == nil && phone == nil { return cloud }
        if base == nil && cloud == nil { return phone }
        return preferPhone ? phone : cloud
    }

    private mutating func mergeRecords(base: [JournalJSON], phone: [JournalJSON], cloud: [JournalJSON], path: String) -> JournalJSON {
        func keyed(_ items: [JournalJSON]) -> [String: JournalJSON] {
            items.reduce(into: [:]) { result, item in if let id = item.recordID { result[id] = item } }
        }
        let b = keyed(base), l = keyed(phone), r = keyed(cloud)
        // Stable local order; cloud-only records follow. No invented IDs or times.
        var ids = [String]()
        for item in phone + cloud + base {
            if let id = item.recordID, !ids.contains(id) { ids.append(id) }
        }
        return .array(ids.compactMap { id in
            combine(base: b[id], phone: l[id], cloud: r[id], path: "\(path).\(id)")
        })
    }
    private func isRecordList(_ path: String) -> Bool {
        ["workouts", "fitnessResults", "checkIns", "fitnessJourney.healthResults"].contains(path)
    }
    private func isPermanentOwnership(_ path: String) -> Bool {
        path.hasPrefix("runnerVault.") && ["earned", "acknowledged", "earnedPoses", "earnedThemes", "earnedOptions", "celebratedThemes"].contains(path.components(separatedBy: ".").last ?? "")
    }
}

private enum SetStrings {
    static func union(_ lhs: [JournalJSON], _ rhs: [JournalJSON]) -> [JournalJSON] {
        var result = lhs
        for item in rhs where !result.contains(item) { result.append(item) }
        return result
    }
}

struct BackupRow: Codable, Sendable {
    let revision: Int
    let payload: JournalJSON
}

struct BackupCheckpoint: Codable {
    var owner: String
    var base: JournalJSON?
    var lastSync: Date?
    // Missing in older checkpoints: fetch the payload once to establish the pair.
    var revision: Int?
}

enum BackupError: LocalizedError {
    case signInAgain, requestFailed, newerJournal, localStorage, changedElsewhere, wrongAccount
    var errorDescription: String? {
        switch self {
        case .signInAgain: "Please log in again. Your progress is still on this phone."
        case .requestFailed: "Couldn’t reach your backup. Your progress is saved on this phone. Try again."
        case .newerJournal: "This backup needs a newer version of EleRun. Update the app before restoring."
        case .localStorage: "Couldn’t save safely on this phone. No local progress has been replaced."
        case .changedElsewhere: "Your backup changed on another phone. Tap Sync now to try again."
        case .wrongAccount: "This saved data is linked to another account. Review before uploading or restoring."
        }
    }
}
