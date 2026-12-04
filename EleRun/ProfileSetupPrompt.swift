import SwiftUI

struct ProfileSetupPrompt: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @State private var showProfile = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    IconBubble(symbol: "person.crop.circle.badge.plus")
                    Text("Make EleRun yours").font(.title.bold())
                    Text("Add your name and basic info.")
                        .font(.body)
                    Text(store.state.isDemo
                         ? "Sample data. Check the measurements. Saving starts your own journal."
                         : "Check your age and measurements. Your workouts and progress stay saved.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    PrimaryButton(title: "Enter my details") { showProfile = true }
                    Button("Not now") { dismiss() }.frame(maxWidth: .infinity, minHeight: 44)
                        .foregroundStyle(.secondary)
                }.padding(24)
            }
            .background(RunStyle.canvas(scheme))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .sheet(isPresented: $showProfile, onDismiss: profileClosed) {
                ProfileEditor(startFresh: store.state.isDemo)
            }
        }.presentationDetents([.medium, .large])
    }
    private func profileClosed() {
        if !store.needsProfileSetup { dismiss() }
    }
}
