import SwiftUI

/// The offline privacy policy, reachable from You › About.
struct PrivacyPolicyView: View {
    var body: some View {
        List {
            Section {
                Text("Effective date: December 24, 2026")
                    .font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
                Text("EleRun keeps your data on your iPhone and, if you use EleRun there, your Apple Watch. There are no accounts, and EleRun doesn’t send your profile, workouts, routes, fitness tests or check-ins to any server.")
            }.emberSection()
            policySection("Apple Watch", text: "Your iPhone and Apple Watch share your workout plan, workout status and heart rate through Apple’s connection between your paired devices. A workout you record on Apple Watch without your iPhone stays on the watch, including heart rate and any outdoor route, until it syncs to EleRun on your iPhone. Quick workouts you don’t sync stay in Watch history until you delete them there.")
            policySection("Your iPhone backup", text: "Your EleRun data is included in your iPhone’s own backup to your computer or iCloud, managed by you through Apple. EleRun doesn’t run its own cloud storage.")
            policySection("Backup files", text: "Export backup file in You › Data creates a file you save or send wherever you choose, such as the Files app. That file and its copies belong to you; EleRun can’t see or delete them. Restore from file loads a file you pick, after saving a safety copy of this phone’s data.")
            policySection("Apple Health", text: "With your permission, EleRun reads height, weight, waist, resting heart rate, heart rate, VO₂ max and date of birth to estimate cardio age and support workouts and fitness tests. EleRun writes workouts, distance, routes and heart rate to Apple Health only when you choose to export. Apple may save the heart rate it measures during a workout to Apple Health itself. You control permissions in Apple Health and can use manual entries instead.")
            policySection("Location and motion", text: "EleRun uses location and motion during workouts and fitness tests for routes, distance and auto-pause. Workout location can continue while the screen is locked or your wrist is down. These readings stay on your iPhone and Apple Watch and are not used for advertising or tracking.")
            policySection("Subscription and tips", text: "Apple handles payments for the subscription and for optional tips. EleRun only sees whether your subscription is active and when it renews or ends, and keeps that on your iPhone and Apple Watch. It never sees your name, card or Apple Account.")
            policySection("No ads or tracking", text: "EleRun has no ads, does not track you across apps or websites, and does not sell your data. Health data is never used for marketing.")
            policySection("Deleting your data", text: "Erase all data and start over in You › Data removes your profile, workouts, routes, fitness tests, check-ins and awards from this phone. Watch workouts still waiting to sync are deleted when your Apple Watch next connects. Delete Watch history on the watch itself. Deleting EleRun from a device also removes its data from that device. None of this affects Apple Health or backup files you exported.")
            contact
        }
        .emberList().font(RunType.body).textSelection(.enabled)
        .navigationTitle("Privacy Policy").navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }

    private func policySection(_ title: String, text: String) -> some View {
        Section(title) { Text(text) }.emberSection()
    }

    private var contact: some View {
        Section("Contact") {
            Text("Questions about your privacy or data?")
            Link("brooks.travis@icloud.com", destination: URL(string: "mailto:brooks.travis@icloud.com")!)
                .font(RunType.subheadline).foregroundStyle(RunStyle.accentText)
                .minimumTapTarget()
        }.emberSection()
    }
}
