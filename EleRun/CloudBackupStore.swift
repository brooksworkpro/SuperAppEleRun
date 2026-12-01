import AuthenticationServices
import Foundation
import Network
import Observation

@MainActor @Observable
final class CloudBackupStore {
    private(set) var signedIn = false
    private(set) var busy = false
    private(set) var status = "Not backed up"
    private(set) var lastSync: Date?
    private(set) var conflict = false
    private(set) var hasPendingChanges = false
    private(set) var offline = false
    private(set) var needsSignIn = false
    var message: String?
    var signInDiagnostic: String?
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
    @ObservationIgnored private var pollTask: Task<Void, Never>?
    @ObservationIgnored private var revocationTask: Task<Void, Never>?
    @ObservationIgnored private var conflictRevision: Int?
    @ObservationIgnored private var revoked = false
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
            identity = try await api.restore()
            if let owner = checkpoint?.owner, let identity, owner != identity.id {
                throw BackupError.wrongAccount
            }
            signedIn = identity != nil
        } catch {
            storageFailed = true
            status = "Backup needs attention"
            message = "Your local journal is safe. EleRun couldn’t open the saved account details, so backup is paused."
        }
        startObservers()
        await foreground()
    }

    func signIn(token: String, nonce: String, appleID: String) async {
        guard !busy, !storageFailed else { return }
        busy = true; message = nil; signInDiagnostic = nil; deleted = false
        do {
            let account = try await api.signIn(token: token, nonce: nonce, appleID: appleID)
            if let owner = checkpoint?.owner, owner != account.id {
                try await api.signOut()
                throw BackupError.wrongAccount
            }
            generation = UUID(); identity = account; signedIn = true; needsSignIn = false
            if checkpoint == nil {
                checkpoint = BackupCheckpoint(owner: account.id)
                try writeCheckpoint()
            }
            busy = false
            await sync()
        } catch {
            busy = false
            message = error.localizedDescription
            status = signedIn ? "Signed in · backup needs attention" : "Sign-in not finished"
        }
    }

    func foreground() async {
        guard let identity, !busy else { return }
        do {
            let state = try await ASAuthorizationAppleIDProvider().credentialState(forUserID: identity.appleID)
            if state == .revoked || state == .notFound {
                await signOut()
                message = "Apple sign-in was disconnected. Your journal remains on this phone. Sign in again to back it up."
                return
            }
        } catch { /* An offline credential check must not sign the user out. */ }
        await sync()
    }

    func sync(preferPhone: Bool? = nil) async {
        guard signedIn, !busy, !storageFailed, let journal, journal.canBackUpJournal else { return }
        guard !conflict || preferPhone != nil else { return }
        guard journal.state.activeSession == nil else {
            hasPendingChanges = true; status = "Will sync after your workout"; return
        }
        busy = true; message = nil; status = "Syncing…"
        let currentGeneration = generation
        defer {
            busy = false
            if revoked { Task { await self.signOut() } }
        }
        do {
            for _ in 0..<3 {
                let remote = try await api.fetchBackup()
                guard currentGeneration == generation else { return }
                let phone = try JournalJSON.snapshot(journal.state)
                let proposed: JournalJSON
                if let remote {
                    _ = try remote.payload.savedState()
                    if checkpoint?.base == nil && JournalRestoreGuard.canReplace(journal.state) {
                        proposed = remote.payload
                    } else {
                        var merge = JournalMerge(preferPhone: preferPhone ?? true)
                        proposed = merge.combine(base: checkpoint?.base, phone: phone, cloud: remote.payload) ?? phone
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
                let accepted: JournalJSON
                if proposed == remote?.payload { accepted = proposed }
                else {
                    guard let row = try await api.saveBackup(proposed, revision: remote?.revision ?? 0) else { continue }
                    accepted = row.payload
                }
                guard currentGeneration == generation else { return }
                // The user can edit or start a workout while the request is in flight.
                // Rebase those changes instead of replacing them with stale data.
                let latest = try JournalJSON.snapshot(journal.state)
                var pending = JournalMerge()
                let rebased = pending.combine(base: phone, phone: latest, cloud: accepted) ?? latest
                var restored = try rebased.savedState()
                restored.preferences?.healthRequested = journal.preferences.healthRequested
                if latest == phone { pauseRestoredSession(&restored) }
                if restored != journal.state {
                    applying = true
                    let saved = journal.commit(restored)
                    applying = false
                    guard saved else { throw BackupError.localStorage }
                }
                checkpoint?.base = accepted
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
        revoked = false
        generation = UUID(); scheduled?.cancel(); scheduled = nil
        do {
            try await api.signOut()
            signedIn = false; identity = nil; conflict = false; message = nil
            status = "Not backed up · journal kept on this phone"
        } catch { message = error.localizedDescription }
        busy = false
    }

    func deleteAccount() async {
        guard signedIn, !busy else { return }
        busy = true
        generation = UUID(); scheduled?.cancel(); scheduled = nil
        do {
            try await api.deleteAccount()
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
    private func pauseRestoredSession(_ state: inout SavedState) {
        guard var active = state.activeSession else { return }
        let last = active.checkpoint ?? active.startedAt
        active.accumulated = active.elapsed(at: last)
        active.resumedAt = nil; active.recovered = true; active.autoPaused = false
        state.activeSession = active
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
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(60)) } catch { return }
                await self?.sync()
            }
        }
        revocationTask = Task { [weak self] in
            for await _ in NotificationCenter.default.notifications(named: ASAuthorizationAppleIDProvider.credentialRevokedNotification) {
                guard let self else { return }
                self.revoked = true
                self.generation = UUID()
                if !self.busy { await self.signOut() }
            }
        }
    }
}
