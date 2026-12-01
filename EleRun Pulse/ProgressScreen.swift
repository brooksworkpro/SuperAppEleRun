import SwiftUI

struct AwardsView: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var section = "Runner"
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
                VStack(alignment: .leading, spacing: 26) {
                    header
                    Picker("Awards collection", selection: $section) {
                        Text("Runner").tag("Runner")
                        Text("Milestones").tag("Milestones")
                    }.pickerStyle(.segmented)
                    if section == "Runner" { runnerCollection } else { milestones }
                }.padding(.horizontal, 24).padding(.top, 16).padding(.bottom, 36)
            }.background(RunStyle.canvas(scheme)).toolbar(.hidden, for: .navigationBar)
                .sheet(item: $selectedBadge) { BadgeDetail(badge: $0) }
                .sheet(item: $selectedReward) { RunnerRewardDetail(item: $0) }
                .fullScreenCover(item: $reveal) { RunnerUnlockReveal(batch: $0) }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            Eyebrow(text: "EleRun · Earned, never bought")
            HStack(alignment: .firstTextBaseline) {
                Text("Awards").font(.largeTitle.weight(.semibold)).tracking(-1.2)
                Spacer()
                NavigationLink { RunnerProgressInfo() } label: {
                    Image(systemName: "info.circle").font(.body.weight(.light)).frame(width: 44, height: 44)
                }.buttonStyle(.plain).foregroundStyle(.secondary).accessibilityLabel("How runner rewards work")
            }
            Text(store.state.isDemo ? "Sample collection · built from the demo journal" : "Every session leaves a signature.")
                .font(.subheadline).foregroundStyle(.secondary)
        }
    }

    private var runnerCollection: some View {
        VStack(alignment: .leading, spacing: 26) {
            runnerHero
            if !vault.pending.isEmpty { newUnlocks }
            tierTrack
            if let next = store.nextRunnerReward { RunnerNextReward(item: next) { selectedReward = next } }
            signaturePieces
            Text("Walks count. Rest days belong. Your collection never expires.")
                .font(.caption).foregroundStyle(.secondary).lineSpacing(3)
        }
    }

    private var runnerHero: some View {
        VStack(spacing: 18) {
            HStack {
                Eyebrow(text: "\(vault.tier.numeral) · \(vault.tier.title) edition")
                Spacer()
                Text("\(vault.ownedCount) / \(RunnerCatalog.all.count) pieces")
                    .font(.caption).monospacedDigit().foregroundStyle(.secondary)
            }
            RunnerStage().frame(height: 300)
            NavigationLink { RunnerCustomizer() } label: {
                HStack {
                    Text("Enter runner studio").font(.subheadline.weight(.medium))
                    Spacer()
                    Image(systemName: "arrow.up.right").font(.subheadline)
                }.padding(.horizontal, 22).frame(minHeight: 56)
                    .foregroundStyle(scheme == .dark ? .black : .white)
                    .background(Color.primary, in: Capsule())
            }.buttonStyle(.plain)
        }
    }

    private var newUnlocks: some View {
        Button { reveal = RunnerRevealBatch(items: vault.pending) } label: {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12).fill(RunStyle.orange.opacity(0.1)).frame(width: 44, height: 44)
                    Image(systemName: "shippingbox").font(.title3.weight(.light)).foregroundStyle(RunStyle.orange)
                }
                VStack(alignment: .leading, spacing: 5) {
                    Text("\(vault.pending.count) new \(vault.pending.count == 1 ? "piece" : "pieces") unlocked").font(.subheadline.weight(.medium))
                    Text("Open your collection.").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "arrow.up.right").font(.caption)
            }.padding(18).background(.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 20))
                .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(RunStyle.orange.opacity(0.25), lineWidth: 0.7))
        }.buttonStyle(.plain).foregroundStyle(.primary)
    }

    private var tierTrack: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("The long game").font(.subheadline.weight(.medium))
                Spacer()
                Text("Six editions").font(.caption).foregroundStyle(.secondary)
            }
            HStack(spacing: 8) {
                ForEach(RunnerTier.allCases) { tier in
                    VStack(spacing: 8) {
                        Capsule().fill(tier.rawValue <= vault.tier.rawValue ? tier.color : Color.primary.opacity(0.08)).frame(height: 3)
                        Text(tier.numeral).font(.caption2).tracking(1)
                            .foregroundStyle(tier.rawValue <= vault.tier.rawValue ? tier.color : .secondary)
                    }.frame(maxWidth: .infinity)
                }
            }
            Text("\(vault.tier.title) is your highest earned edition. Each piece has its own milestone.")
                .font(.caption).foregroundStyle(.secondary).lineSpacing(3)
        }.padding(.vertical, 4)
    }

    private var signaturePieces: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Worth the journey").font(.title3.weight(.medium)).tracking(-0.4)
                Spacer()
                NavigationLink("All 70") { RunnerCustomizer() }.font(.caption)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(["suit-titanium", "shoes-legacy", "effect-archive"], id: \.self) { id in
                        if let item = RunnerCatalog.item(id) {
                            RunnerRewardCard(item: item, vault: vault, activity: store.runnerActivity) { selectedReward = item }
                                .frame(width: 158)
                        }
                    }
                }
            }
        }
    }

    private var milestones: some View {
        VStack(alignment: .leading, spacing: 26) {
            HStack {
                Text("Your milestones").font(.title2.weight(.medium)).tracking(-0.5)
                Spacer()
                Text("\(badges.filter(\.earned).count) / \(badges.count)").font(.caption).foregroundStyle(.secondary)
            }
            filters
            LazyVGrid(columns: columns, spacing: 30) {
                ForEach(filtered) { badge in badgeButton(badge) }
            }
            Text("Your original achievement collection. Every award reflects your saved journal—not a reason to push past your limits.")
                .font(.caption).foregroundStyle(.secondary).lineSpacing(3)
        }
    }
    private var filters: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(["All", "Distance", "Holidays", "Heart", "Consistency", "Comebacks"], id: \.self) { category in
                    Button { filter = category } label: {
                        Text(category).font(.caption.weight(.medium)).padding(.horizontal, 16).frame(minHeight: 44)
                            .foregroundStyle(filter == category ? RunStyle.canvas(scheme) : Color.primary.opacity(0.7))
                            .background(filter == category ? Color.primary : RunStyle.card(scheme), in: Capsule())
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
