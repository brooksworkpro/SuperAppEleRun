import SwiftUI

struct BackupWelcomeView: View {
    @Environment(CloudBackupStore.self) private var backup
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Image(systemName: "figure.run.circle.fill").font(.system(size: 64)).foregroundStyle(RunStyle.orange)
                    Text("Keep your progress").font(.largeTitle.bold())
                    Text("Sign in with Apple to back up your journal and restore it on another iPhone.").font(.title3)
                    Text("Backup includes your profile, health entries, workouts, routes and earned items. It is stored privately by EleRun using Supabase, not used for advertising.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    if backup.signedIn {
                        Label(backup.status, systemImage: "icloud").font(.headline)
                        Button("Continue") { dismiss() }.buttonStyle(.borderedProminent)
                    } else {
                        AppleBackupButton()
                        Button("Skip — continue without signing in") { dismiss() }
                            .font(.headline).frame(maxWidth: .infinity, minHeight: 48)
                    }
                    Text("Signing in is optional. All features stay free, and your journal always works offline. You can sign in later on the You page.")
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
                Label("Back up your progress", systemImage: "icloud").font(.headline)
                Text("Optional backup includes health entries, workouts and routes, stored privately with Supabase.")
                    .font(.caption).foregroundStyle(.secondary)
                AppleBackupButton()
                Button("Not now") { skipped = true }.font(.subheadline).frame(minHeight: 44)
            }.runCard()
        }
    }
}
