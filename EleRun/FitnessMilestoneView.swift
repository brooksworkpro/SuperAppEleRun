import SwiftUI

struct FitnessProgressCard: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @State private var milestone: FitnessMilestone?
    @State private var showProfile = false
    private var progress: FitnessProgress { store.fitnessProgress }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                IconBubble(symbol: progress.atOwnAge ? "sparkles" : "waveform.path", color: progress.improved ? RunStyle.positive(scheme) : RunStyle.blue)
                VStack(alignment: .leading, spacing: 4) {
                    Eyebrow(text: progress.isProfileEstimate ? "Profile estimate" : "Fitness results")
                    Text(progress.title).font(.headline)
                }
            }
            Text(progress.detail).font(.caption).foregroundStyle(.secondary)
            if store.fitnessResults.isEmpty {
                Button { showProfile = true } label: {
                    Text(store.isProfileEstimate ? "Update profile estimate" : "Complete profile for an estimate").minimumTapTarget()
                }.font(.subheadline.weight(.semibold)).foregroundStyle(.primary).frame(minHeight: 44)
            }
            if !store.state.isDemo, let pending = store.state.fitnessJourney?.pending {
                Button { milestone = pending } label: {
                    Label("A milestone to celebrate", systemImage: "party.popper.fill")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(.primary).frame(minHeight: 44)
                }
            }
        }.runCard(subdued: scheme == .dark)
            .navigationPage(item: $milestone) { CardioAgeReveal(milestone: $0) }
            .sheet(isPresented: $showProfile) { ProfileEditor(startFresh: false) }
    }
}
