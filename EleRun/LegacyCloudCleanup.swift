import Foundation
import Security

/// EleRun used to offer an optional cloud account. On the first launch after updating, remove
/// what it left on the phone: sign-in tokens in Keychain, the sync checkpoint file and its
/// small bookkeeping files. The journal and workout recovery files are never touched.
enum LegacyCloudCleanup {
    private static let doneKey = "elerun.legacyCloudCleanup-v1"
    /// Every token and pending email sign-in was stored under this one Keychain service.
    private static let keychainService = "app.rork.7j5j2p2uu7hr0fcg8wx53.cloud-account"
    private static let retiredFiles = ["cloud-checkpoint-v1.json", "sample-restore-fingerprint-v1"]
    private static let retiredDefaults = ["appleBackupHomeSkipped", "appleBackupWelcomeSeen-v1"]

    static func runIfNeeded() {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: doneKey) else { return }
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrService as String: keychainService]
        let status = SecItemDelete(query as CFDictionary)
        let keychainCleared = status == errSecSuccess || status == errSecItemNotFound
        let directory = URL.applicationSupportDirectory.appendingPathComponent("EleRun", isDirectory: true)
        var filesCleared = true
        for name in retiredFiles {
            let url = directory.appendingPathComponent(name)
            guard FileManager.default.fileExists(atPath: url.path) else { continue }
            do { try FileManager.default.removeItem(at: url) } catch { filesCleared = false }
        }
        retiredDefaults.forEach(defaults.removeObject(forKey:))
        // Keychain and protected files can be unavailable before first unlock: retry next launch.
        if keychainCleared && filesCleared {
            defaults.set(true, forKey: doneKey)
        } else {
            NSLog("EleRun legacy account cleanup incomplete; will retry next launch.")
        }
    }
}
