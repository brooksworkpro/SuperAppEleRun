import SwiftUI

struct BackupWelcomeView: View {
    @Environment(CloudBackupStore.self) private var backup
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Image(systemName: "figure.run.circle.fill").font(.system(size: 64)).foregroundStyle(RunStyle.orange)
                    Text("Back up your progress.").font(.largeTitle.bold())
                    if backup.signedIn && !backup.needsPasswordReset {
                        Label(backup.status, systemImage: "cloud")
                        Button("Continue") { dismiss() }.buttonStyle(.feedbackProminent)
                    } else if !backup.accountMismatch {
                        if !backup.needsPasswordReset { NativeAppleSignIn() }
                        EmailAccountForm(requiresBackupConsent: true)
                    }
                    if backup.accountMismatch { NavigationLink("Review account choice") { AccountBackupView() } }
                    Button("Skip — use EleRun without an account") { dismiss() }
                        .font(.headline).frame(maxWidth: .infinity, minHeight: 48).disabled(backup.busy)
                        .accessibilityIdentifier("account.skip")
                }.padding(28)
            }.navigationTitle("Welcome to EleRun").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .topBarLeading) { AppBackButton() } }
                .interactiveDismissDisabled(backup.busy)
        }
    }
}

struct HomeBackupCard: View {
    @Environment(CloudBackupStore.self) private var backup
    @AppStorage("appleBackupHomeSkipped") private var skipped = false
    var body: some View {
        if !backup.signedIn && !skipped {
            VStack(alignment: .leading, spacing: 12) {
                Label("Keep your progress", systemImage: "cloud").font(.headline)
                Text("Optional backup for workouts, measurements, awards and settings.").font(.caption).foregroundStyle(.secondary)
                NavigationLink("Sign up or log in") { AccountBackupView() }.font(.headline)
                Button("Not now") { skipped = true }.font(.subheadline).frame(minHeight: 44)
            }.runCard()
        }
    }
}
