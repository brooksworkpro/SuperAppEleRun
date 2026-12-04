import SwiftUI

struct AwardsView: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var filter = "All"
    private var badges: [RunBadge] { RunBadge.badges(store: store) }
    private var filtered: [RunBadge] { filter == "All" ? badges : badges.filter { $0.category == filter } }
    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 12), count: typeSize.isAccessibilitySize ? 2 : 3)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: RunStyle.sectionSpacing) {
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

    private var overview: some View {
        VStack(spacing: 16) { runnerCard; tierCard }
    }

    private var runnerCard: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 16)) : AnyLayout(HStackLayout(spacing: 16))
        return NavigationLink { RunnerCustomizer() } label: {
            VStack(alignment: .leading, spacing: 16) {
                layout {
                    RunnerStage(animated: false).frame(height: 196)
                        .frame(maxWidth: typeSize.isAccessibilitySize ? .infinity : 148)
                    VStack(alignment: .leading, spacing: 10) {
                        Eyebrow(text: "Level \(store.level)")
                        Text(store.levelName).font(.title2.bold())
                        SwiftUI.ProgressView(value: store.levelJourney.fraction).tint(.secondary)
                        Text(store.levelJourney.remaining).font(.caption).monospacedDigit().foregroundStyle(.secondary)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
                RunnerUnlockProgress()
            }.runCard()
        }.buttonStyle(.feedbackPlain).foregroundStyle(.primary)
            .accessibilityHint("Customize your runner.")
            .accessibilityIdentifier("awards.yourRunner")
    }

    private var tierCard: some View {
        let journey = store.tierJourney
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 16)) : AnyLayout(HStackLayout(spacing: 16))
        return NavigationLink { TierScreen() } label: {
            layout {
                TierEmblem(tier: journey.tier).frame(width: 76, height: 76)
                VStack(alignment: .leading, spacing: 8) {
                    Text(journey.tier.name).font(.headline)
                    SwiftUI.ProgressView(value: journey.fraction).tint(journey.tier.color)
                    Text(journey.next.map { "Next: \($0.name)" } ?? "The top tier").font(.caption).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            }.runCard()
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
        NavigationLink { BadgeDetail(badge: badge) } label: {
            VStack(spacing: 8) {
                BadgeEmblem(badge: badge).frame(height: 84)
                Text(badge.title).font(.caption.weight(.semibold))
                    .multilineTextAlignment(.center).foregroundStyle(badge.earned ? .primary : .secondary)
                    .frame(minHeight: 34, alignment: .top)
            }.frame(maxWidth: .infinity)
        }.buttonStyle(.feedbackPlain).accessibilityLabel("\(badge.title), \(badge.earned ? "earned" : "locked"). View requirements")
    }
}

struct BadgeDetail: View {
    @Environment(\.colorScheme) private var scheme
    let badge: RunBadge
    var body: some View {
        ScrollView {
            VStack(spacing: RunStyle.sectionSpacing) {
                BadgeEmblem(badge: badge).frame(width: 220, height: 220).padding(.vertical, 24)
                VStack(spacing: 12) {
                    Eyebrow(text: badge.category)
                    Text(badge.title).font(.title.bold()).multilineTextAlignment(.center)
                    Text(badge.requirement).font(.body).foregroundStyle(.secondary).multilineTextAlignment(.center).lineSpacing(4)
                    Label(badge.earned ? "Achievement earned" : "Not yet. You’ll get there.", systemImage: badge.earned ? "checkmark.seal.fill" : "lock.fill")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(badge.earned ? RunStyle.orange : .secondary).padding(.top, 6)
                }
            }.padding(24)
        }.background(RunStyle.canvas(scheme))
            .navigationTitle("Award").navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
    }
}
