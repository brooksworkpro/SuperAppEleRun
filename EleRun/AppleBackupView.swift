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
        .confirmationDialog("Sign out?", isPresented: $confirmSignOut, titleVisibility: .visible) {
            Button("Sign out") { Task { await backup.signOut() } }
        } message: { Text("Your journal stays on this phone. Changes won’t be backed up until you log in again.") }
        .confirmationDialog("Delete account and backup?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete account", role: .destructive) { Task { await backup.deleteAccount() } }
        } message: { Text("This permanently deletes your EleRun cloud account and backup on every phone. The journal on this phone is kept.") }
        .confirmationDialog("Use this account for this phone’s progress?", isPresented: $confirmTransfer, titleVisibility: .visible) {
            Button("Use this account") { Task { await backup.confirmAccountChange() } }
        } message: { Text("Your existing journal will be combined with this account’s backup. The old account’s backup is not deleted. Conflicting edits will ask for a choice.") }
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
        footer: { Text("Your workouts, measurements, awards and settings stay on this phone. An account only adds backup and restore. Changes sync when EleRun is open and connected; active workouts sync after they end.") }
    }
    private var transferSection: some View {
        Section("Different backup account") {
            Text("This phone was linked to another account. Your local progress has not been changed or uploaded.")
            Button("Use this account for my progress") { confirmTransfer = true }.disabled(backup.busy)
            Button("Cancel and log out") { Task { await backup.signOut() } }.disabled(backup.busy)
        }
    }
    private var conflictSection: some View {
        Section {
            Text("Some of the same information changed on two phones. Choose which edits to keep for those items. Other changes and new workouts from both phones are combined.")
            Button("Keep this phone’s edits") { Task { await backup.sync(preferPhone: true) } }.disabled(backup.busy)
            Button("Keep the backup’s edits") { Task { await backup.sync(preferPhone: false) } }.disabled(backup.busy)
        } header: { Text("Review changes") }
        footer: { Text("Nothing on this phone is replaced until you choose. Edited and deleted versions follow that choice in the backup too.") }
    }
    private var privacySection: some View {
        Section("What gets backed up") {
            Text("Your profile, measurements, check-ins, saved workouts and routes, fitness results, awards, runner collection and settings.")
            Text("This includes health readings saved in your journal. Your private backup is stored by EleRun using Supabase, linked to your account, and used only to save and restore progress—not for advertising.")
            Text("Apple Health and phone permissions don’t transfer. You choose them again on each phone. Payments are separate.")
            Text("No account is required. All features remain free. Signing out or deleting your cloud account keeps your journal on this phone.")
        }.font(.subheadline)
    }
    private var accountSection: some View {
        Section("Account") {
            if !backup.hasPassword && !backup.needsPasswordReset {
                DisclosureGroup("Add email & password") { EmailAccountForm(addingCredentials: true) }
                Text("Keep this existing backup account by adding email credentials before you sign out. Apple sign-in is no longer offered.").font(.caption).foregroundStyle(.secondary)
            }
            Button("Sign out") { confirmSignOut = true }.disabled(backup.busy)
            Button("Delete account & backup", role: .destructive) { confirmDelete = true }.disabled(backup.busy)
        }
    }
}
