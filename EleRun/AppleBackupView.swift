import AuthenticationServices
import CryptoKit
import SwiftUI

struct AppleBackupSection: View {
    @Environment(CloudBackupStore.self) private var backup
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Section {
            if backup.signedIn {
                NavigationLink { AppleBackupView() } label: {
                    Label {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("Apple backup").font(.headline)
                            Text(backup.status).font(.caption).foregroundStyle(.secondary)
                        }
                    } icon: { Image(systemName: "icloud").foregroundStyle(RunStyle.orange) }
                }
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    Label("Keep your progress", systemImage: "icloud").font(.headline)
                    Text("Sign in to back up your journal and restore it on a new phone.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    AppleBackupButton()
                    NavigationLink("About cloud backup") { AppleBackupView() }.font(.caption)
                }.padding(.vertical, 6)
            }
            if backup.conflict {
                NavigationLink("Review changes from another phone") { AppleBackupView() }
                    .foregroundStyle(RunStyle.orange)
            }
        } header: { Text("Your progress") }
        footer: {
            if !backup.signedIn {
                Text("Signing in turns on backup of your journal, including health entries and routes. It’s optional. Every feature stays free.")
            }
        }
        .listRowBackground(RunStyle.card(scheme))
        .accessibilityIdentifier("you.appleBackup")
    }
}

private struct AppleBackupButton: View {
    @Environment(CloudBackupStore.self) private var backup
    @Environment(\.colorScheme) private var scheme
    @State private var nonce = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SignInWithAppleButton(.signIn) { request in
                let alphabet = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-._")
                var random = SystemRandomNumberGenerator()
                nonce = String((0..<32).map { _ in alphabet.randomElement(using: &random)! })
                request.requestedScopes = [.email]
                request.nonce = SHA256.hash(data: Data(nonce.utf8)).map { String(format: "%02x", $0) }.joined()
            } onCompletion: { result in handle(result) }
            .signInWithAppleButtonStyle(scheme == .dark ? .white : .black)
            .frame(height: 50).clipShape(RoundedRectangle(cornerRadius: 12))
            .disabled(backup.busy)
            if backup.busy { ProgressView("Connecting…").font(.caption) }
            if let message = backup.message { Text(message).font(.caption).foregroundStyle(.secondary) }
            #if targetEnvironment(simulator)
            Button("Continue on this device") { backup.simulatorNotice = true }.font(.caption)
            if backup.simulatorNotice {
                Text("You can use every feature here without signing in. To try Apple backup, use EleRun on a real iPhone. No cloud backup has been created.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            #endif
        }
    }
    private func handle(_ result: Result<ASAuthorization, any Error>) {
        switch result {
        case .success(let authorization):
            guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                  let data = credential.identityToken, let token = String(data: data, encoding: .utf8), !nonce.isEmpty else {
                backup.message = "Apple couldn’t finish signing in. Please try again."
                return
            }
            let rawNonce = nonce
            nonce = ""
            let appleID = credential.user
            Task { await backup.signIn(token: token, nonce: rawNonce, appleID: appleID) }
        case .failure(let error):
            nonce = ""
            if (error as? ASAuthorizationError)?.code != .canceled {
                backup.message = "Apple sign-in couldn’t finish. Check your connection and try again. Your journal is still on this phone."
            }
        }
    }
}

struct AppleBackupView: View {
    @Environment(CloudBackupStore.self) private var backup
    @State private var confirmSignOut = false
    @State private var confirmDelete = false

    var body: some View {
        List {
            statusSection
            if backup.conflict { conflictSection }
            privacySection
            if backup.signedIn { accountSection }
            if backup.deleted { deletedSection }
        }
        .navigationTitle("Apple backup").navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Sign out of Apple backup?", isPresented: $confirmSignOut, titleVisibility: .visible) {
            Button("Sign out") { Task { await backup.signOut() } }
        } message: { Text("Your journal stays on this phone. New changes won’t be backed up until you sign in again.") }
        .confirmationDialog("Delete cloud account and backup?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete cloud account", role: .destructive) { Task { await backup.deleteAccount() } }
        } message: {
            Text("This permanently deletes your EleRun cloud account and backup. The journal on this phone is kept. Other signed-in phones can no longer use this account until you sign in again.")
        }
    }
    private var statusSection: some View {
        Section {
            Label(backup.status, systemImage: backup.signedIn ? "icloud" : "iphone")
                .font(.headline).padding(.vertical, 5)
            if let last = backup.lastSync, backup.signedIn {
                LabeledContent("Last completed sync") { Text(last, format: .dateTime.month().day().hour().minute()) }
                    .font(.subheadline)
            }
            if backup.signedIn {
                Button { Task { await backup.sync() } } label: {
                    HStack { Text("Sync now"); if backup.busy { Spacer(); ProgressView() } }
                }.disabled(backup.busy)
                if let message = backup.message { Text(message).font(.caption).foregroundStyle(.secondary) }
                if backup.needsSignIn { AppleBackupButton() }
            } else {
                Text("Sign in with the same Apple ID on your new phone. Your saved journal will restore automatically.")
                    .font(.subheadline).foregroundStyle(.secondary)
                AppleBackupButton()
            }
        } header: { Text("Backup & restore") }
        footer: { Text("Offline changes stay on your phone and sync when EleRun is open and connected. A workout in progress stays on this phone; saved workouts sync after it ends.") }
    }
    private var conflictSection: some View {
        Section {
            Text("Some of the same information was changed on two phones. Choose which edits to use for those items. Other changes and new workouts from both phones are combined.")
                .font(.subheadline)
            Button("Keep this phone’s edits") { Task { await backup.sync(preferPhone: true) } }.disabled(backup.busy)
            Button("Keep the backup’s edits") { Task { await backup.sync(preferPhone: false) } }.disabled(backup.busy)
        } header: { Text("Review changes") }
        footer: { Text("Nothing on this phone is replaced until you choose. Choosing an edited or deleted version applies that choice to the backup too.") }
    }
    private var privacySection: some View {
        Section("What gets backed up") {
            Text("Your profile, measurements, check-ins, saved workouts and routes, fitness results, earned items and settings.")
            Text("This includes health readings already saved in your journal. Your private backup is stored by EleRun using Supabase and is linked to your Apple sign-in account. It’s used for backup and restore, not advertising.")
            Text("Apple Health permission and phone permissions don’t transfer. You choose them again on each phone. Payments are separate from your journal.")
            Text("You can keep using EleRun without an account. Sign out to stop syncing, or delete your cloud account below to remove its backup. Your journal remains on this phone.")
        }.font(.subheadline)
    }
    private var accountSection: some View {
        Section("Account") {
            Button("Sign out") { confirmSignOut = true }.disabled(backup.busy)
            Button("Delete cloud account & backup", role: .destructive) { confirmDelete = true }.disabled(backup.busy)
        }
    }
    private var deletedSection: some View {
        Section("Cloud account deleted") {
            Text("Your local journal is still here. To also remove EleRun from your Apple sign-in list, follow Apple’s instructions.")
            Link("Manage Sign in with Apple", destination: URL(string: "https://support.apple.com/en-us/102571")!)
        }.font(.subheadline)
    }
}
