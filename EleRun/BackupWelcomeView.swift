import SwiftUI

struct BackupWelcomeView: View {
    @Environment(CloudBackupStore.self) private var backup
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Image(systemName: "figure.run.circle.fill").font(RunType.largeTitle).foregroundStyle(RunStyle.primaryText)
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
                        .buttonStyle(SecondaryButtonStyle()).disabled(backup.busy)
                        .accessibilityIdentifier("account.skip")
                }.padding(28)
            }.emberScreen().navigationTitle("Welcome to EleRun").navigationBarTitleDisplayMode(.inline)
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
                Label("Keep your progress", systemImage: "cloud").font(RunType.headline)
                Text("Optional backup for workouts, measurements, awards and settings.").font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
                NavigationLink("Sign up or log in") { AccountBackupView() }.buttonStyle(SecondaryButtonStyle())
                Button("Not now") { skipped = true }
                    .font(RunType.footnote).foregroundStyle(RunStyle.secondaryText).frame(minHeight: 44)
            }.runCard()
        }
    }
}
