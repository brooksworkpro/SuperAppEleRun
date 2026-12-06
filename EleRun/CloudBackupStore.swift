import Foundation
import Network
import Observation

@MainActor @Observable
final class CloudBackupStore {
    private(set) var signedIn = false
    private(set) var busy = true
    private(set) var status = "Not backed up"
    private(set) var lastSync: Date?
    private(set) var conflict = false
    private(set) var hasPendingChanges = false
    private(set) var offline = false
    private(set) var needsSignIn = false
    var message: String?
    private(set) var needsPasswordReset = false
    private(set) var accountMismatch = false
    private(set) var email: String?
    private(set) var hasPassword = false
    private(set) var deletedAppleAccount = false
    @ObservationIgnored private var appleSignInActive = false
    @ObservationIgnored private var checkAppleAccess = true
    @ObservationIgnored private var pendingAccount: CloudIdentity?
    var deleted = false
    #if targetEnvironment(simulator)
    var simulatorNotice = false
    #endif

    @ObservationIgnored private let api = CloudAccountAPI()
    @ObservationIgnored private weak var journal: EleRunStore?
    @ObservationIgnored private var identity: CloudIdentity?
    @ObservationIgnored private var checkpoint: BackupCheckpoint?
    @ObservationIgnored private var storageFailed = false
    @ObservationIgnored private var started = false
    @ObservationIgnored private var applying = false
    @ObservationIgnored private var generation = UUID()
    @ObservationIgnored private var scheduled: Task<Void, Never>?
    @ObservationIgnored private var monitorTask: Task<Void, Never>?
    @ObservationIgnored private var conflictRevision: Int?
    @ObservationIgnored private let checkpointURL = URL.applicationSupportDirectory
        .appending(path: "EleRun/cloud-checkpoint-v1.json")

    func start(journal: EleRunStore) async {
        guard !started else { return }
        started = true
        self.journal = journal
        journal.journalDidSave = { [weak self] in self?.localChanged() }
        do {
            if FileManager.default.fileExists(atPath: checkpointURL.path) {
                checkpoint = try JSONDecoder().decode(BackupCheckpoint.self, from: Data(contentsOf: checkpointURL))
                lastSync = checkpoint?.lastSync
            }
            let restored = try await api.restore()
            needsPasswordReset = await api.requiresPasswordReset()
            if let restored { try connect(restored) }
        } catch {
            storageFailed = true
            status = "Backup needs attention"
            message = "Your local data is safe. EleRun couldn’t open the saved account details, so backup is paused."
        }
        busy = false
        startObservers()
        await foreground()
    }

    func authenticate(email: String, password: String, creating: Bool) async {
        guard !busy, !storageFailed, !accountMismatch else { return }
        busy = true; message = nil; deleted = false
        do {
            let account: CloudIdentity?
            if creating { account = try await api.signUp(email: email, password: password) }
            else { account = try await api.signIn(email: email, password: password) }
            if let account {
                needsPasswordReset = false
                try connect(account)
            } else { message = "Check your inbox to confirm your email, then log in here. Your progress is still on this phone." }
        } catch {
            signedIn = false; identity = nil; needsSignIn = true
            status = "Log in to back up your progress"
            message = error.localizedDescription
        }
        busy = false
        if signedIn { await sync() }
    }

    func beginAppleSignIn() {
        guard !busy, !storageFailed, !accountMismatch, !needsPasswordReset else { return }
        appleSignInActive = true; busy = true; message = nil; deleted = false
    }

    func cancelAppleSignIn(error: (any Error)? = nil) {
        guard appleSignInActive else { return }
        appleSignInActive = false; busy = false
        message = error?.localizedDescription
    }

    func authenticateWithApple(_ credential: AppleSignInCredential) async {
        guard appleSignInActive, !storageFailed, !accountMismatch else { return }
        appleSignInActive = false
        do {
            let account = try await api.signInWithApple(credential)
            needsPasswordReset = false; checkAppleAccess = false
            try connect(account)
        } catch {
            signedIn = false; identity = nil; needsSignIn = true
            status = "Sign in to back up your progress"
            message = error.localizedDescription
        }
        busy = false
        if signedIn { await sync() }
    }

    func appleAccessChanged() {
        checkAppleAccess = true
        if signedIn { schedule() }
    }

    private func connect(_ account: CloudIdentity) throws {
        if let owner = checkpoint?.owner, owner != account.id {
            pendingAccount = account; accountMismatch = true
            signedIn = false; status = "Review account choice"
            return
        }
        if checkpoint == nil {
            let saved = checkpoint
            checkpoint = BackupCheckpoint(owner: account.id)
            do { try writeCheckpoint() } catch { checkpoint = saved; throw error }
        }
        generation = UUID(); identity = account; signedIn = true; needsSignIn = false
        email = account.email; hasPassword = account.hasPassword
        accountMismatch = false; pendingAccount = nil
    }

    func confirmAccountChange() async {
        guard !busy, let account = pendingAccount, !storageFailed else { return }
        busy = true
        let original = checkpoint
        do {
            // Explicit consent only: start a fresh merge base, keeping both journals.
            checkpoint = BackupCheckpoint(owner: account.id)
            try writeCheckpoint()
            try connect(account)
        } catch { checkpoint = original; message = error.localizedDescription }
        busy = false
        if signedIn { await sync() }
    }

    func requestRecovery(email: String) async {
        guard !busy, !storageFailed else { return }
        busy = true; message = nil
        do {
            try await api.requestRecovery(email: email)
            message = "If the account exists, a reset email is on its way. Open it on this iPhone to set a new password."
        } catch { message = error.localizedDescription }
        busy = false
    }

    func handleCallback(_ url: URL) async {
        guard !busy, !storageFailed else {
            message = "An account request is still finishing. Reopen the email link when it finishes."; return
        }
        busy = true; message = nil
        do {
            let (account, recovery) = try await api.handleCallback(url)
            needsPasswordReset = recovery
            try connect(account)
            message = recovery ? "Choose a new password to finish resetting your account." : "Email confirmed."
        } catch {
            signedIn = false; identity = nil; needsSignIn = true
            message = error.localizedDescription
        }
        busy = false
        if !needsPasswordReset && signedIn { await sync() }
    }

    func saveCredentials(email: String?, password: String) async {
        guard signedIn, !busy, !accountMismatch else { return }
        busy = true; message = nil
        var notice: String?
        do {
            let account = try await api.updateCredentials(email: email, password: password)
            identity = account; self.email = account.email; hasPassword = true
            needsPasswordReset = false; needsSignIn = false
            notice = email == nil ? "Password saved." : "Password saved. If your email changed, confirm it using the email before signing out."
        } catch { message = error.localizedDescription }
        busy = false
        if let notice {
            await sync()
            if message == nil { message = notice }
        }
    }

    func foreground() async {
        checkAppleAccess = true
        guard identity != nil, !busy else { return }
        await sync()
    }

    func sync(preferPhone: Bool? = nil) async {
        guard signedIn, !busy, !storageFailed, !needsPasswordReset, !accountMismatch,
              let journal, journal.canBackUpJournal else { return }
        guard !conflict || preferPhone != nil else { return }
        guard journal.state.activeSession == nil else {
            hasPendingChanges = true; status = "Will sync after your workout"; return
        }
        busy = true; message = nil; status = "Syncing…"
        let currentGeneration = generation
        defer { busy = false }
        do {
            if checkAppleAccess {
                checkAppleAccess = false
                try await api.validateAppleCredential()
            }
            for _ in 0..<3 {
                let revision = try await api.fetchBackupRevision()
                guard currentGeneration == generation else { return }
                let fetched: BackupRow?
                if let revision {
                    if checkpoint?.revision == revision, let base = checkpoint?.base {
                        fetched = BackupRow(revision: revision, payload: base)
                    } else {
                        fetched = try await api.fetchBackup()
                        guard currentGeneration == generation else { return }
                    }
                } else { fetched = nil }
                let remote = fetched.map { BackupRow(revision: $0.revision, payload: $0.payload.withoutActiveSession) }
                guard journal.state.activeSession == nil else {
                    hasPendingChanges = true; status = "Will sync after your workout"; return
                }
                let phone = try JournalJSON.snapshot(journal.state)
                let proposed: JournalJSON
                if let remote {
                    _ = try remote.payload.savedState()
                    if checkpoint?.base == nil && JournalRestoreGuard.canReplace(journal.state) {
                        proposed = remote.payload
                    } else {
                        var merge = JournalMerge(preferPhone: preferPhone ?? true)
                        proposed = merge.combine(base: checkpoint?.base?.withoutActiveSession, phone: phone, cloud: remote.payload) ?? phone
                        if !merge.conflicts.isEmpty && (preferPhone == nil || conflictRevision != remote.revision) {
                            conflict = true; conflictRevision = remote.revision
                            status = "Choose which edits to keep"
                            return
                        }
                    }
                } else { proposed = phone }
                _ = try proposed.savedState()
                // Read revision + compare-and-swap prevents one phone overwriting a
                // backup uploaded by another phone during this request.
                let needsSessionRemoval = fetched?.payload["activeSession"] != nil
                let acceptedRow: BackupRow
                if let remote, proposed == remote.payload, !needsSessionRemoval { acceptedRow = remote }
                else {
                    guard let row = try await api.saveBackup(proposed, revision: remote?.revision ?? 0) else { continue }
                    acceptedRow = row
                }
                guard currentGeneration == generation else { return }
                let accepted = acceptedRow.payload.withoutActiveSession
                // The user can edit or start a workout while the request is in flight.
                // Rebase those changes instead of replacing them with stale data.
                let latest = try JournalJSON.snapshot(journal.state)
                var pending = JournalMerge()
                let rebased = pending.combine(base: phone, phone: latest, cloud: accepted) ?? latest
                var restored = try rebased.savedState()
                restored.preferences?.healthRequested = journal.preferences.healthRequested
                // Cloud never restores or replaces this phone's live recording.
                restored.activeSession = journal.state.activeSession
                if restored != journal.state {
                    applying = true
                    let saved = journal.commit(restored)
                    applying = false
                    guard saved else { throw BackupError.localStorage }
                }
                checkpoint?.base = accepted
                checkpoint?.revision = acceptedRow.revision
                checkpoint?.lastSync = Date()
                try writeCheckpoint()
                lastSync = checkpoint?.lastSync
                conflict = false; conflictRevision = nil
                hasPendingChanges = try JournalJSON.snapshot(journal.state) != accepted
                status = hasPendingChanges ? "Changes waiting to sync" : "Backed up"
                if hasPendingChanges { schedule() }
                return
            }
            throw BackupError.changedElsewhere
        } catch AppleSignInError.revoked {
            generation = UUID(); scheduled?.cancel(); scheduled = nil
            do { try await api.clear() } catch { storageFailed = true }
            signedIn = false; identity = nil; needsSignIn = true
            email = nil; hasPassword = false; hasPendingChanges = true
            status = "Sign in again to resume backup"
            message = AppleSignInError.revoked.localizedDescription
        } catch is CancellationError {
            status = "Changes waiting to sync"
        } catch BackupError.signInAgain {
            needsSignIn = true
            hasPendingChanges = true
            status = "Sign in again to resume backup"
            message = BackupError.signInAgain.localizedDescription
        } catch {
            hasPendingChanges = true
            status = offline ? "Offline · saved on this phone" : "Backup needs attention"
            message = error.localizedDescription
        }
    }

    func signOut() async {
        guard !busy else { return }
        busy = true
        generation = UUID(); scheduled?.cancel(); scheduled = nil
        do {
            try await api.signOut()
            signedIn = false; identity = nil; conflict = false; message = nil
            pendingAccount = nil; accountMismatch = false; needsPasswordReset = false
            needsSignIn = false; email = nil; hasPassword = false
            status = "Not backed up · progress kept on this phone"
        } catch { message = error.localizedDescription }
        busy = false
    }

    func deleteAccount() async {
        guard signedIn, !busy else { return }
        busy = true
        generation = UUID(); scheduled?.cancel(); scheduled = nil
        do {
            let usedApple = identity?.hasAppleSignIn == true
            try await api.deleteAccount()
            deletedAppleAccount = usedApple
            // Cloud deletion is permanent. The independently usable local journal
            // is retained, as explicitly stated by the confirmation in the UI.
            try? FileManager.default.removeItem(at: checkpointURL)
            checkpoint = nil; identity = nil; signedIn = false; lastSync = nil
            conflict = false; deleted = true; status = "Cloud account deleted"
        } catch { message = error.localizedDescription }
        busy = false
    }

    private func localChanged() {
        guard !applying else { return }
        hasPendingChanges = true
        if signedIn { status = offline ? "Offline · saved on this phone" : "Changes waiting to sync"; schedule() }
    }
    private func schedule() {
        scheduled?.cancel()
        scheduled = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(3)) } catch { return }
            guard let self else { return }
            self.scheduled = nil
            await self.sync()
        }
    }
    private func writeCheckpoint() throws {
        guard let checkpoint else { return }
        try FileManager.default.createDirectory(at: checkpointURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(checkpoint)
        try data.write(to: checkpointURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
    private func startObservers() {
        monitorTask = Task { [weak self] in
            let monitor = NWPathMonitor()
            for await path in monitor {
                guard let self else { return }
                self.offline = path.status != .satisfied
                if !self.offline { self.schedule() }
                else if self.signedIn { self.status = "Offline · saved on this phone" }
            }
        }
    }
}
