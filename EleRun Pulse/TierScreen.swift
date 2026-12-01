import SwiftUI

struct TierScreen: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                hero
                Text("Time moving or distance. Your way.").font(.title2.bold())
                Text("Walks and runs both count. Reach each tier through saved moving time or entered distance, whichever gets you there first. These are milestones, not training targets.")
                    .font(.subheadline).foregroundStyle(.secondary).lineSpacing(4)
                VStack(spacing: 0) {
                    ForEach(RewardJourney.tiers) { tier in tierRow(tier) }
                }.padding(.horizontal, 16).background(RunStyle.card(scheme), in: RoundedRectangle(cornerRadius: 24))
                Text("No deadline, no speed requirement. Take recovery days whenever you need them. Distance is manually entered, not GPS-verified.")
                    .font(.footnote).foregroundStyle(.secondary)
            }.padding(20).padding(.bottom, 20)
        }.background(RunStyle.canvas(scheme)).navigationTitle("Your tier").navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
    }

    private var hero: some View {
        let journey = store.tierJourney
        return VStack(spacing: 16) {
            TierEmblem(tier: journey.tier).frame(width: 172, height: 172)
            Text(journey.tier.name).font(.largeTitle.bold())
            Text(journey.tier.blurb).font(.subheadline).foregroundStyle(.secondary)
            HStack {
                Text(String(format: "%.1f hours moving", journey.hours))
                Spacer()
                Text(store.preferences.units.distance(journey.miles * 1.609344))
            }.font(.caption).monospacedDigit().foregroundStyle(.secondary)
            SwiftUI.ProgressView(value: journey.fraction).tint(journey.tier.color)
            Text(journey.next.map { "Next: \($0.name)" } ?? "You’ve reached Solar")
                .font(.subheadline.weight(.semibold)).foregroundStyle(journey.tier.color)
        }.frame(maxWidth: .infinity).runCard()
    }

    private func tierRow(_ tier: JourneyTier) -> some View {
        let reached = store.tierJourney.tier.index >= tier.index
        return HStack(spacing: 16) {
            TierEmblem(tier: tier, locked: !reached).frame(width: 58, height: 58)
            VStack(alignment: .leading, spacing: 5) {
                Text(tier.name).font(.headline)
                Text(tier.index == 0 ? "Where it all begins" : "\(Int(tier.hours)) hours or \(store.preferences.units.distance(tier.miles * 1.609344))")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Image(systemName: reached ? "checkmark.circle.fill" : "lock.fill")
                .font(.subheadline).foregroundStyle(reached ? tier.color : .secondary)
        }.padding(.vertical, 14).accessibilityElement(children: .combine)
    }
}
