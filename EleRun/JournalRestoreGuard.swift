import CryptoKit
import Foundation

/// Only a newly seeded, unchanged journal may be replaced automatically.
/// Older demo journals may contain real edits, so the demo flag alone is unsafe.
enum JournalRestoreGuard {
    private static var url: URL {
        URL.applicationSupportDirectory.appending(path: "EleRun/sample-restore-fingerprint-v1")
    }
    static func markNewSample(_ state: SavedState) {
        guard let digest = try? fingerprint(state) else { return }
        try? digest.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
    static func canReplace(_ state: SavedState) -> Bool {
        guard state.isDemo, let original = try? Data(contentsOf: url), let current = try? fingerprint(state) else { return false }
        return original == current
    }
    private static func fingerprint(_ state: SavedState) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return Data(SHA256.hash(data: try encoder.encode(state)))
    }
}
