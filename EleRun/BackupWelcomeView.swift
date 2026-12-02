import SwiftUI

struct BackupWelcomeView: View {
    @Environment(CloudBackupStore.self) private var backup
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Image(systemName: "figure.run.circle.fill").font(.system(size: 64)).foregroundStyle(RunStyle.orange)
                    Text("Your progress,\nwherever you go.").font(.largeTitle.bold())
                    Text("An optional account saves your workouts, measurements, awards and settings, ready for your next iPhone.").font(.title3)
                    Text("Your private backup includes saved health entries and routes and is stored with Supabase. It is only for backup and restore, never advertising.").font(.caption).foregroundStyle(.secondary)
                    if backup.signedIn && !backup.needsPasswordReset {
                        Label(backup.status, systemImage: "cloud")
                        Button("Continue") { dismiss() }.buttonStyle(.borderedProminent)
                    } else if !backup.accountMismatch { EmailAccountForm() }
                    if backup.accountMismatch { NavigationLink("Review account choice") { AccountBackupView() } }
                    Button("Skip — use EleRun without an account") { dismiss() }
                        .font(.headline).frame(maxWidth: .infinity, minHeight: 48).disabled(backup.busy)
                        .accessibilityIdentifier("account.skip")
                    Text("EleRun stays free. Nothing is locked behind an account. Your progress stays on this phone, and you can sign up or log in later from You.")
                        .font(.footnote).foregroundStyle(.secondary)
                }.padding(28)
            }.navigationTitle("Welcome to EleRun").navigationBarTitleDisplayMode(.inline)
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
                Text("Optional email backup for workouts, measurements, awards and settings.").font(.caption).foregroundStyle(.secondary)
                NavigationLink("Sign up or log in") { AccountBackupView() }.font(.headline)
                Button("Not now") { skipped = true }.font(.subheadline).frame(minHeight: 44)
            }.runCard()
        }
    }
}
