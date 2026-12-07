import SwiftUI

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
