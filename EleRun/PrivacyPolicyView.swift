import SwiftUI

/// The same offline policy is reachable from About and the optional account flow.
struct PrivacyPolicyView: View {
    var body: some View {
        List {
            Section {
                Text("Effective date: December 10, 2026")
                    .font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
                Text("Your profile, workouts, routes, fitness tests and check-ins stay on this phone unless you turn on optional backup. You can use EleRun without an account.")
            }.emberSection()
            policySection("Apple Health", text: "With your permission, EleRun reads height, weight, waist, resting heart rate, heart rate, VO₂ max and date of birth to estimate cardio age and support workouts and fitness tests. EleRun writes workouts, distance and routes to Apple Health only when you choose to export. You control permissions in Apple Health and can use manual entries instead.")
            policySection("Location and motion", text: "EleRun uses location and motion during workouts and fitness tests for routes, distance and auto-pause. Workout location can continue while the screen is locked. These readings are not used for advertising or tracking you across other apps.")
            policySection("Optional backup", text: "If you choose Apple or email sign-in and enable backup, your first name, profile, measurements, workouts with routes, heart rate readings and notes, fitness tests, check-ins, awards, collection and settings are stored in EleRun’s Supabase backup. Your backup is private to your account. Signing out pauses backup and keeps this phone’s data. Supabase and RevenueCat process this data only to run these features for EleRun, and protect it at least as well as this policy describes.")
            policySection("Optional tips", text: "Apple processes in-app tips, and RevenueCat manages purchase status. EleRun does not share health data, workout routes or profile details with RevenueCat. Tips are optional and do not unlock features.")
            policySection("No ads or tracking", text: "EleRun has no ads, does not track you across apps or websites, and does not sell your data. Health data is never used for marketing.")
            policySection("Deleting your data", text: "Delete account & backup on the Account & backup screen permanently deletes your cloud account and backup. This phone’s data stays until you delete the app. Deleting the app alone does not delete an existing cloud account or backup.")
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
