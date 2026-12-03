import SwiftUI

struct AwardsView: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var filter = "All"
    @State private var selectedBadge: RunBadge?
    private var badges: [RunBadge] { RunBadge.badges(store: store) }
    private var filtered: [RunBadge] { filter == "All" ? badges : badges.filter { $0.category == filter } }
    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 12), count: typeSize.isAccessibilitySize ? 2 : 3)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    header
                    overview
                    filters
                    LazyVGrid(columns: columns, spacing: 22) {
                        ForEach(filtered) { badge in badgeButton(badge) }
                    }
                    if filtered.isEmpty {
                        ContentUnavailableView("More to look forward to", systemImage: "medal", description: Text("Your saved activities will appear here as milestones."))
                    }
                }.padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 30)
            }
            .background(RunStyle.canvas(scheme)).toolbar(.hidden, for: .navigationBar)
            .sheet(item: $selectedBadge) { BadgeDetail(badge: $0) }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "figure.run").foregroundStyle(RunStyle.orange)
                Text("EleRun").foregroundStyle(.secondary)
            }.font(.caption.weight(.bold))
            Text("Awards").font(.system(size: 38, weight: .bold)).tracking(-0.8)
            Text("\(badges.filter(\.earned).count) of \(badges.count) earned\(store.state.isDemo ? " · sample journey" : "")")
                .font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var overview: some View {
        if typeSize.isAccessibilitySize {
            VStack(spacing: 12) { runnerCard; tierCard }
        } else {
            HStack(alignment: .top, spacing: 12) { runnerCard; tierCard }
        }
    }

    private var runnerCard: some View {
        NavigationLink { RunnerCustomizer() } label: {
            VStack(alignment: .leading, spacing: 8) {
                RunnerStage(animated: false).frame(height: 92).frame(maxWidth: .infinity)
                Eyebrow(text: "Level \(store.level)", color: RunStyle.orange)
                Text(store.levelName).font(.headline).lineLimit(1).minimumScaleFactor(0.75)
                SwiftUI.ProgressView(value: store.levelJourney.fraction).tint(RunStyle.orange)
                Text(store.levelJourney.remaining).font(.caption).monospacedDigit().foregroundStyle(.secondary)
            }.summaryCard(scheme: scheme)
        }.buttonStyle(.feedbackPlain).foregroundStyle(.primary)
            .accessibilityLabel("Your runner, level \(store.level), \(store.levelName). Customize your runner.")
            .accessibilityIdentifier("awards.yourRunner")
    }

    private var tierCard: some View {
        let journey = store.tierJourney
        return NavigationLink { TierScreen() } label: {
            VStack(alignment: .leading, spacing: 8) {
                TierEmblem(tier: journey.tier).frame(width: 92, height: 92).frame(maxWidth: .infinity)
                Eyebrow(text: "Your tier", color: journey.tier.color)
                Text(journey.tier.name).font(.headline)
                SwiftUI.ProgressView(value: journey.fraction).tint(journey.tier.color)
                Text(journey.next.map { "Next: \($0.name)" } ?? "The top tier").font(.caption).foregroundStyle(.secondary)
            }.summaryCard(scheme: scheme)
        }.buttonStyle(.feedbackPlain).foregroundStyle(.primary).accessibilityIdentifier("awards.yourTier")
    }

    private var filters: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(["All", "Distance", "Holidays", "Heart", "Comebacks", "Consistency"], id: \.self) { category in
                    Button { filter = category } label: {
                        Text(category).font(.subheadline.weight(.semibold)).padding(.horizontal, 14).frame(minHeight: 44)
                            .foregroundStyle(filter == category ? Color.white : Color.primary)
                            .background(filter == category ? RunStyle.orange : RunStyle.card(scheme), in: Capsule())
                            .overlay(Capsule().strokeBorder(filter == category ? .clear : RunStyle.hairline(scheme), lineWidth: 1))
                    }.buttonStyle(.feedbackPlain).accessibilityAddTraits(filter == category ? .isSelected : [])
                }
            }
        }
    }

    private func badgeButton(_ badge: RunBadge) -> some View {
        Button { selectedBadge = badge } label: {
            VStack(spacing: 8) {
                BadgeEmblem(badge: badge).frame(height: 84)
                Text(badge.title).font(.caption.weight(.semibold))
                    .multilineTextAlignment(.center).foregroundStyle(badge.earned ? .primary : .secondary)
                    .frame(minHeight: 34, alignment: .top)
            }.frame(maxWidth: .infinity)
        }.buttonStyle(.feedbackPlain).accessibilityLabel("\(badge.title), \(badge.earned ? "earned" : "locked"). View requirements")
    }
}

private extension View {
    func summaryCard(scheme: ColorScheme) -> some View {
        self.padding(14).frame(maxWidth: .infinity, alignment: .leading)
            .background(RunStyle.card(scheme), in: RoundedRectangle(cornerRadius: 22))
            .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(RunStyle.hairline(scheme).opacity(0.7), lineWidth: 0.5))
    }
}

struct BadgeDetail: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    let badge: RunBadge
    var body: some View {
        ScrollView {
            VStack(spacing: 26) {
                HStack {
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.subheadline.weight(.semibold)).frame(width: 44, height: 44)
                            .background(RunStyle.card(scheme), in: Circle())
                    }.buttonStyle(.feedbackPlain).accessibilityLabel("Close medal")
                }
                BadgeEmblem(badge: badge).frame(width: 220, height: 220).padding(.vertical, 24)
                VStack(spacing: 12) {
                    Eyebrow(text: badge.category)
                    Text(badge.title).font(.title.bold()).multilineTextAlignment(.center)
                    Text(badge.requirement).font(.body).foregroundStyle(.secondary).multilineTextAlignment(.center).lineSpacing(4)
                    Label(badge.earned ? "Achievement earned" : "Not yet. You’ll get there.", systemImage: badge.earned ? "checkmark.seal.fill" : "lock.fill")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(badge.earned ? RunStyle.orange : .secondary).padding(.top, 6)
                }
            }.padding(24)
        }.background(RunStyle.canvas(scheme)).presentationDetents([.large])
    }
}
