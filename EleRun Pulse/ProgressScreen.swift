import SwiftUI

struct AwardsView: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var filter = "All"
    @State private var selectedBadge: RunBadge?
    @State private var selectedReward: RunnerReward?
    @State private var reveal: RunnerRevealBatch?
    private var badges: [RunBadge] { RunBadge.badges(store: store) }
    private var vault: RunnerVault { store.runnerVault }
    private var filtered: [RunBadge] { filter == "All" ? badges : badges.filter { $0.category == filter } }
    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 18), count: typeSize.isAccessibilitySize ? 2 : 3)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    header
                    overview
                    if !vault.pending.isEmpty { newUnlocks }
                    if let next = store.nextRunnerReward { RunnerNextReward(item: next) { selectedReward = next } }
                    filters
                    LazyVGrid(columns: columns, spacing: 30) {
                        ForEach(filtered) { badge in badgeButton(badge) }
                    }
                }.padding(.horizontal, 22).padding(.top, 18).padding(.bottom, 36)
            }
            .background(RunStyle.canvas(scheme)).toolbar(.hidden, for: .navigationBar)
            .sheet(item: $selectedBadge) { BadgeDetail(badge: $0) }
            .sheet(item: $selectedReward) { RunnerRewardDetail(item: $0) }
            .fullScreenCover(item: $reveal) { RunnerUnlockReveal(batch: $0) }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 9) {
            Eyebrow(text: "EleRun")
            Text("Awards").font(.largeTitle.weight(.semibold)).tracking(-1.2)
            Text(store.state.isDemo ? "\(badges.filter(\.earned).count) of \(badges.count) earned · sample journey" : "\(badges.filter(\.earned).count) of \(badges.count) earned")
                .font(.subheadline).foregroundStyle(.secondary)
        }
    }

    private var overview: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 12) { runnerCard; collectionCard }
            VStack(spacing: 14) { runnerCard; collectionCard }
        }
    }

    private var runnerCard: some View {
        NavigationLink { RunnerCustomizer() } label: {
            VStack(alignment: .leading, spacing: 12) {
                RunnerStage().frame(height: 142).frame(maxWidth: .infinity)
                Eyebrow(text: "Level \(store.level)")
                HStack {
                    Text("Your runner").font(.headline.weight(.medium))
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.caption2)
                }
                SwiftUI.ProgressView(value: Double(store.totalXP % 500), total: 500).tint(RunStyle.orange)
                Text("\(500 - store.totalXP % 500) XP to next level").font(.caption2).foregroundStyle(.secondary)
            }
            .padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(RunStyle.card(scheme), in: RoundedRectangle(cornerRadius: 24))
            .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(.primary.opacity(0.06), lineWidth: 0.7))
        }.buttonStyle(.plain).foregroundStyle(.primary).accessibilityIdentifier("awards.yourRunner")
    }

    private var collectionCard: some View {
        NavigationLink { RunnerCustomizer() } label: {
            VStack(alignment: .leading, spacing: 12) {
                TierEmblem().frame(width: 106, height: 106).frame(height: 142).frame(maxWidth: .infinity)
                Eyebrow(text: "Your collection")
                Text(vault.tier.title).font(.headline.weight(.medium))
                SwiftUI.ProgressView(value: Double(vault.ownedCount), total: Double(RunnerCatalog.all.count))
                    .tint(Color(red: 0.73, green: 0.67, blue: 0.54))
                Text("\(vault.ownedCount) of \(RunnerCatalog.all.count) pieces").font(.caption2).foregroundStyle(.secondary)
            }
            .padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(RunStyle.card(scheme), in: RoundedRectangle(cornerRadius: 24))
            .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(.primary.opacity(0.06), lineWidth: 0.7))
        }.buttonStyle(.plain).foregroundStyle(.primary)
    }

    private var newUnlocks: some View {
        Button { reveal = RunnerRevealBatch(items: vault.pending) } label: {
            HStack(spacing: 12) {
                Image(systemName: "checkmark.seal").font(.title3.weight(.light)).foregroundStyle(RunStyle.orange)
                Text("\(vault.pending.count) new \(vault.pending.count == 1 ? "piece" : "pieces") earned").font(.subheadline)
                Spacer()
                Text("Reveal").font(.caption.weight(.medium))
                Image(systemName: "chevron.right").font(.caption2)
            }.padding(18).background(RunStyle.orange.opacity(0.06), in: RoundedRectangle(cornerRadius: 18))
        }.buttonStyle(.plain).foregroundStyle(.primary)
    }

    private var filters: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(["All", "Distance", "Holidays", "Heart", "Consistency", "Comebacks"], id: \.self) { category in
                    Button { filter = category } label: {
                        Text(category).font(.subheadline.weight(.medium)).padding(.horizontal, 16).frame(minHeight: 44)
                            .foregroundStyle(filter == category ? Color.white : Color.primary.opacity(0.75))
                            .background(filter == category ? RunStyle.orange : RunStyle.card(scheme), in: Capsule())
                    }.buttonStyle(.plain).accessibilityAddTraits(filter == category ? .isSelected : [])
                }
            }
        }
    }

    private func badgeButton(_ badge: RunBadge) -> some View {
        Button { selectedBadge = badge } label: {
            VStack(spacing: 12) {
                BadgeEmblem(badge: badge).aspectRatio(1, contentMode: .fit)
                Text(badge.title).font(.caption.weight(badge.earned ? .medium : .regular))
                    .multilineTextAlignment(.center).lineSpacing(2)
                    .foregroundStyle(badge.earned ? .primary : .secondary).frame(minHeight: 34, alignment: .top)
            }
        }.buttonStyle(.plain).accessibilityLabel("\(badge.title), \(badge.earned ? "earned" : "locked"). View requirements")
    }
}

struct BadgeDetail: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    let badge: RunBadge
    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                Capsule().fill(.secondary.opacity(0.3)).frame(width: 28, height: 3).padding(.bottom, 2)
                BadgeEmblem(badge: badge).frame(width: 172, height: 172)
                VStack(spacing: 12) {
                    Eyebrow(text: badge.earned ? "Achievement earned" : "Collection · \(badge.category)")
                    Text(badge.title).font(.title2.weight(.medium)).tracking(-0.5).multilineTextAlignment(.center)
                    Text(badge.requirement).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center).lineSpacing(4)
                }
                PrimaryButton(title: "Got it") { dismiss() }
            }.padding(28)
        }.background(RunStyle.canvas(scheme)).presentationDetents([.medium, .large])
    }
}
