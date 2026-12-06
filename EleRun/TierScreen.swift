import SwiftUI

struct TierScreen: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                hero
                Text("Moving time or distance.").font(.title2.bold())
                Text("Walks and runs count. Tiers use saved moving time or entered distance.")
                    .font(.subheadline).foregroundStyle(.secondary).lineSpacing(4)
                SettingsGroup {
                    ForEach(RewardJourney.tiers) { tier in tierRow(tier) }
                }
                Text("No deadline or speed requirement. Distance is entered, not GPS-verified.")
                    .font(.footnote).foregroundStyle(.secondary)
            }.padding(20).padding(.bottom, 20)
        }.emberScreen().navigationTitle("Your tier").navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
    }

    private var hero: some View {
        let journey = store.tierJourney
        return VStack(spacing: 16) {
            TierEmblem(tier: journey.tier).frame(width: 172, height: 172)
            Text(journey.tier.name).font(.largeTitle.bold())
            Text(journey.tier.blurb).font(.subheadline).foregroundStyle(.secondary)
            HStack {
                Text(String(format: "%.0f hours moving", journey.hours))
                Spacer()
                Text(store.preferences.units.distance(journey.miles * 1.609344))
            }.font(.caption).monospacedDigit().foregroundStyle(.secondary)
            SwiftUI.ProgressView(value: journey.fraction).tint(RunStyle.primaryText)
            Text(journey.next.map { "Next: \($0.name)" } ?? "You’ve reached Solar")
                .font(RunType.subheadline).foregroundStyle(RunStyle.secondaryText)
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
                .font(RunType.subheadline).foregroundStyle(reached ? RunStyle.positiveText : RunStyle.secondaryText)
        }.padding(.vertical, 14).accessibilityElement(children: .combine)
    }
}
