import SwiftUI

struct AccountBackupSection: View {
    @Environment(CloudBackupStore.self) private var backup
    var body: some View {
        Section {
            NavigationLink { AccountBackupView() } label: {
                Label {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(backup.signedIn ? "Account & backup" : "Save your progress").font(.headline)
                        Text(backup.signedIn ? backup.status : "Optional email account · all features stay free")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                } icon: { Image(systemName: "cloud").foregroundStyle(RunStyle.orange) }
            }
        }
    }
}

struct AccountBackupView: View {
    @Environment(CloudBackupStore.self) private var backup
    @State private var confirmSignOut = false
    @State private var confirmDelete = false
    @State private var confirmTransfer = false
    var body: some View {
        List {
            statusSection
            if backup.accountMismatch { transferSection }
            if backup.conflict { conflictSection }
            privacySection
            if backup.signedIn { accountSection }
            if backup.deleted { Section { Text("Your cloud account and backup were deleted. Your journal remains on this phone.") } }
        }
        .navigationTitle("Account & backup").navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .confirmationDialog("Sign out?", isPresented: $confirmSignOut, titleVisibility: .visible) {
            Button("Sign out") { Task { await backup.signOut() } }
        } message: { Text("Your journal stays here. Backup pauses until you log in again.") }
        .confirmationDialog("Delete account and backup?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete account", role: .destructive) { Task { await backup.deleteAccount() } }
        } message: { Text("Permanently deletes your cloud account and backup on all phones. This phone’s journal stays.") }
        .confirmationDialog("Use this account for this phone’s progress?", isPresented: $confirmTransfer, titleVisibility: .visible) {
            Button("Use this account") { Task { await backup.confirmAccountChange() } }
        } message: { Text("This journal merges with the account’s backup. The old backup stays. Conflicting edits ask you to choose.") }
    }
    private var statusSection: some View {
        Section {
            Label(backup.status, systemImage: backup.signedIn ? "cloud" : "iphone").font(.headline)
            if let email = backup.email, backup.signedIn { Text(email).font(.subheadline) }
            if let last = backup.lastSync, backup.signedIn {
                LabeledContent("Last completed sync") { Text(last, format: .dateTime.month().day().hour().minute()) }.font(.subheadline)
            }
            if backup.signedIn && !backup.needsSignIn && !backup.needsPasswordReset {
                Button("Sync now") { Task { await backup.sync() } }.disabled(backup.busy)
                if let message = backup.message { Text(message).font(.caption).foregroundStyle(.secondary) }
            } else if !backup.accountMismatch { EmailAccountForm() }
        } header: { Text("Backup & restore") }
        footer: { Text("Optional backup and restore. Sync runs while EleRun is open. Active workouts sync after ending.") }
    }
    private var transferSection: some View {
        Section("Different backup account") {
            Text("This phone was linked to another account. Nothing changed or uploaded.")
            Button("Use this account for my progress") { confirmTransfer = true }.disabled(backup.busy)
            Button("Cancel and log out") { Task { await backup.signOut() } }.disabled(backup.busy)
        }
    }
    private var conflictSection: some View {
        Section {
            Text("Changes conflict across phones. Choose which edits to keep. Other changes merge automatically.")
            Button("Keep this phone’s edits") { Task { await backup.sync(preferPhone: true) } }.disabled(backup.busy)
            Button("Keep the backup’s edits") { Task { await backup.sync(preferPhone: false) } }.disabled(backup.busy)
        } header: { Text("Review changes") }
        footer: { Text("Nothing changes until you choose. Your choice covers edits and deletions.") }
    }
    private var privacySection: some View {
        Section("What gets backed up") {
            Text("Profile, measurements, check-ins, workouts, routes, fitness results, awards, collection, and settings.")
            Text("Backup includes saved Health readings. Supabase stores it privately, linked to your account. Used only for backup and restore, never advertising.")
            Text("Set Health access and phone permissions again on each phone. Payments are separate.")
            Text("Accounts are optional. Signing out or deleting your account keeps this phone’s journal.")
        }.font(.subheadline)
    }
    private var accountSection: some View {
        Section("Account") {
            if !backup.hasPassword && !backup.needsPasswordReset {
                DisclosureGroup("Add email & password") { EmailAccountForm(addingCredentials: true) }
                Text("Add email and password before signing out. Apple sign-in is no longer available.").font(.caption).foregroundStyle(.secondary)
            }
            Button("Sign out") { confirmSignOut = true }.disabled(backup.busy)
            Button("Delete account & backup", role: .destructive) { confirmDelete = true }.disabled(backup.busy)
        }
    }
}
