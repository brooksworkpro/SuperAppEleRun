import SwiftUI

struct AwardsView: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var filter = "All"
    @State private var selectedBadge: RunBadge?
    private var badges: [RunBadge] { RunBadge.badges(store: store) }
    private var earnedCount: Int { badges.filter(\.earned).count }
    private var filtered: [RunBadge] { filter == "All" ? badges : badges.filter { $0.category == filter } }
    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 18), count: typeSize.isAccessibilitySize ? 2 : 3)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 30) {
                    header
                    tierCard
                    runnerLink
                    collectionHeader
                    filters
                    LazyVGrid(columns: columns, spacing: 30) {
                        ForEach(filtered) { badge in badgeButton(badge) }
                    }
                    Text("Earned at your own pace. Every award reflects your saved journal—not a reason to push past your limits.")
                        .font(.caption).foregroundStyle(.secondary).lineSpacing(3).padding(.top, 10)
                }.padding(.horizontal, 24).padding(.top, 16).padding(.bottom, 36)
            }.background(RunStyle.canvas(scheme)).toolbar(.hidden, for: .navigationBar)
                .sheet(item: $selectedBadge) { BadgeDetail(badge: $0) }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            Eyebrow(text: "EleRun · Achievements")
            HStack(alignment: .firstTextBaseline) {
                Text("Awards").font(.largeTitle.weight(.semibold)).tracking(-1.2)
                Spacer()
                Text("\(earnedCount) / \(badges.count)").font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
            }
            Text(store.state.isDemo ? "Your collection · sample journey" : "A collection built with consistency.")
                .font(.subheadline).foregroundStyle(.secondary)
        }
    }

    private var tierCard: some View {
        NavigationLink { RunnerCustomizer() } label: {
            HStack(spacing: 18) {
                VStack(alignment: .leading, spacing: 12) {
                    Eyebrow(text: "Your tier")
                    Text(store.tierName).font(.title.weight(.medium)).tracking(-0.7)
                    Text("Level \(store.level) · \(store.levelName)")
                        .font(.caption).foregroundStyle(.secondary)
                    SwiftUI.ProgressView(value: Double(min(store.level, 5)), total: 5)
                        .tint(scheme == .dark ? Color(white: 0.76) : Color(white: 0.35))
                        .padding(.top, 3)
                }.frame(maxWidth: .infinity, alignment: .leading)
                TierEmblem().frame(width: 108, height: 116)
            }.padding(.vertical, 8).runCard()
        }.buttonStyle(.plain).accessibilityLabel("\(store.tierName) tier. Level \(store.level). Open your runner and rewards.")
    }

    private var runnerLink: some View {
        NavigationLink { RunnerCustomizer() } label: {
            HStack(spacing: 16) {
                Image(systemName: "figure.run").font(.system(size: 26, weight: .light))
                    .foregroundStyle(.secondary).frame(width: 40, height: 44)
                VStack(alignment: .leading, spacing: 5) {
                    Text("Your runner").font(.subheadline.weight(.medium))
                    Text("\(500 - store.totalXP % 500) XP to Level \(store.level + 1)")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                Image(systemName: "arrow.up.right").font(.caption).foregroundStyle(.secondary)
            }.padding(.vertical, 2)
        }.buttonStyle(.plain)
    }

    private var collectionHeader: some View {
        HStack {
            Text("Collection").font(.title3.weight(.medium)).tracking(-0.4)
            Spacer()
            Text("\(earnedCount) earned").font(.caption).foregroundStyle(.secondary)
        }.padding(.top, 6)
    }

    private var filters: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(["All", "Distance", "Holidays", "Heart", "Consistency", "Comebacks"], id: \.self) { category in
                    Button { filter = category } label: {
                        Text(category).font(.caption.weight(.medium))
                            .padding(.horizontal, 16).frame(minHeight: 44)
                            .foregroundStyle(filter == category ? RunStyle.canvas(scheme) : Color.primary.opacity(0.7))
                            .background(filter == category ? Color.primary : RunStyle.card(scheme), in: Capsule())
                    }.buttonStyle(.plain).accessibilityAddTraits(filter == category ? .isSelected : [])
                }
            }
        }.padding(.top, -16)
    }

    private func badgeButton(_ badge: RunBadge) -> some View {
        Button { selectedBadge = badge } label: {
            VStack(spacing: 12) {
                BadgeEmblem(badge: badge).aspectRatio(1, contentMode: .fit)
                Text(badge.title).font(.caption.weight(badge.earned ? .medium : .regular))
                    .multilineTextAlignment(.center).lineSpacing(2)
                    .foregroundStyle(badge.earned ? .primary : .secondary)
                    .frame(minHeight: 34, alignment: .top)
            }
        }.buttonStyle(.plain)
            .accessibilityLabel("\(badge.title), \(badge.earned ? "earned" : "locked"). View requirements")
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
                    Text(badge.requirement).font(.subheadline).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center).lineSpacing(4)
                }
                PrimaryButton(title: "Got it") { dismiss() }
            }.padding(28)
        }.background(RunStyle.canvas(scheme)).presentationDetents([.medium, .large])
    }
}
