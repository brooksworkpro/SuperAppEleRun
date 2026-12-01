import SwiftUI

struct AwardsView: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var filter = "All"
    @State private var selectedBadge: RunBadge?
    private var badges: [RunBadge] { RunBadge.badges(store: store) }
    private var filtered: [RunBadge] { filter == "All" ? badges : badges.filter { $0.category == filter } }
    private var columns: [GridItem] { Array(repeating: GridItem(.flexible(), spacing: 12), count: typeSize.isAccessibilitySize ? 2 : 3) }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    header
                    heroCards
                    filters
                    LazyVGrid(columns: columns, spacing: 24) {
                        ForEach(filtered) { badge in badgeButton(badge) }
                    }
                    Text("Every win has its own pace. Awards come from your saved journal, never from a need to do more than feels right.")
                        .font(.caption).foregroundStyle(.secondary).padding(.top, 8)
                }.padding(20).padding(.bottom, 24)
            }.background(RunStyle.canvas(scheme)).toolbar(.hidden, for: .navigationBar)
                .sheet(item: $selectedBadge) { BadgeDetail(badge: $0) }
        }
    }
    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("EleRun", systemImage: "figure.run").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            Text("Awards").font(.largeTitle.bold()).tracking(-1)
            Text("\(badges.filter(\.earned).count) of \(badges.count) earned\(store.state.isDemo ? " · sample journey" : "")")
                .font(.subheadline).foregroundStyle(.secondary)
        }.padding(.top, 8)
    }
    private var heroCards: some View {
        HStack(alignment: .top, spacing: 12) {
            NavigationLink { RunnerCustomizer() } label: {
                VStack(alignment: .leading, spacing: 9) {
                    RunnerStage().frame(height: 100)
                    Text("LEVEL \(store.level)").font(.caption.weight(.semibold)).tracking(1.5).foregroundStyle(RunStyle.orange)
                    Text(store.levelName).font(.headline)
                    SwiftUI.ProgressView(value: Double(store.totalXP % 500), total: 500).tint(RunStyle.orange)
                    Text("\(500 - store.totalXP % 500) XP to go").font(.caption2).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, alignment: .leading).runCard()
            }.buttonStyle(.plain)
            NavigationLink { RunnerCustomizer() } label: {
                VStack(alignment: .leading, spacing: 9) {
                    TierEmblem().frame(height: 100)
                    Text("YOUR TIER").font(.caption.weight(.semibold)).tracking(1.5).foregroundStyle(Color(red: 0.74, green: 0.71, blue: 0.61))
                    Text(store.tierName).font(.headline)
                    SwiftUI.ProgressView(value: Double(min(store.level, 5)), total: 5).tint(.gray)
                    Text("Your runner & rewards").font(.caption2).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, alignment: .leading).runCard()
            }.buttonStyle(.plain)
        }
    }
    private var filters: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(["All", "Distance", "Holidays", "Heart", "Consistency", "Comebacks"], id: \.self) { category in
                    Button { filter = category } label: {
                        Text(category).font(.subheadline.weight(.medium)).padding(.horizontal, 15).padding(.vertical, 10)
                            .foregroundStyle(filter == category ? .white : .primary)
                            .background(filter == category ? RunStyle.orange : RunStyle.card(scheme), in: Capsule())
                            .overlay(Capsule().strokeBorder(.primary.opacity(0.08)))
                    }.buttonStyle(.plain).accessibilityAddTraits(filter == category ? .isSelected : [])
                }
            }
        }
    }
    private func badgeButton(_ badge: RunBadge) -> some View {
        Button { selectedBadge = badge } label: {
            VStack(spacing: 9) {
                BadgeEmblem(badge: badge).aspectRatio(1, contentMode: .fit)
                Text(badge.title).font(.caption.weight(.medium)).multilineTextAlignment(.center)
                    .foregroundStyle(badge.earned ? .primary : .secondary).frame(minHeight: 32, alignment: .top)
            }
        }.buttonStyle(.plain).accessibilityLabel("\(badge.title), \(badge.earned ? "earned" : "locked"). View requirements")
    }
}

struct BadgeEmblem: View {
    let badge: RunBadge
    private var color: Color { badge.earned ? badge.color : Color(white: 0.32) }
    var body: some View {
        GeometryReader { geometry in
            let size = min(geometry.size.width, geometry.size.height)
            ZStack {
                Image(systemName: badge.shape).resizable().scaledToFit()
                    .foregroundStyle(LinearGradient(colors: [color.opacity(0.65), color, color.opacity(0.65)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .shadow(color: color.opacity(badge.earned ? 0.18 : 0), radius: 8)
                Image(systemName: badge.shape).resizable().scaledToFit().padding(size * 0.055)
                    .foregroundStyle(LinearGradient(colors: [.white.opacity(0.48), .clear, .black.opacity(0.35)], startPoint: .top, endPoint: .bottom))
                Image(systemName: badge.shape).resizable().scaledToFit().padding(size * 0.08).foregroundStyle(color)
                Image(systemName: badge.shape).resizable().scaledToFit().padding(size * 0.105).foregroundStyle(.white.opacity(0.16))
                Image(systemName: badge.shape).resizable().scaledToFit().padding(size * 0.12).foregroundStyle(color)
                mark(size: size).foregroundStyle(badge.earned ? .white : Color(white: 0.59)).shadow(color: .black.opacity(0.2), radius: 1, y: 2)
                if !badge.earned {
                    Image(systemName: "lock.fill").font(.system(size: max(9, size * 0.12))).foregroundStyle(.white.opacity(0.9))
                        .padding(4).background(.black.opacity(0.5), in: Circle()).offset(y: size * 0.32)
                }
            }.padding(size * 0.04)
        }.accessibilityHidden(true)
    }
    @ViewBuilder private func mark(size: Double) -> some View {
        if let number = badge.number {
            VStack(spacing: 1) {
                Image(systemName: badge.symbol).font(.system(size: size * 0.12, weight: .bold))
                Text(number).font(.system(size: size * (number.count > 3 ? 0.23 : 0.30), weight: .heavy, design: .rounded))
            }
        } else { Image(systemName: badge.symbol).font(.system(size: size * 0.34, weight: .semibold)) }
    }
}

struct TierEmblem: View {
    var body: some View {
        ZStack {
            Image(systemName: "diamond.fill").resizable().scaledToFit()
                .foregroundStyle(LinearGradient(colors: [.white, Color(red: 0.70, green: 0.66, blue: 0.53)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .shadow(color: .white.opacity(0.2), radius: 12)
            Image(systemName: "diamond").resizable().scaledToFit().foregroundStyle(.white.opacity(0.5)).padding(3)
            Image(systemName: "waveform.path.ecg").font(.largeTitle.bold()).foregroundStyle(.white)
        }.padding(8).accessibilityHidden(true)
    }
}

struct BadgeDetail: View {
    @Environment(\.dismiss) private var dismiss
    let badge: RunBadge
    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                BadgeEmblem(badge: badge).frame(width: 120, height: 120)
                Eyebrow(text: badge.earned ? "You earned this" : "A future little win")
                Text(badge.title).font(.title.bold()).multilineTextAlignment(.center)
                Text(badge.requirement).foregroundStyle(.secondary).multilineTextAlignment(.center)
                PrimaryButton(title: "Got it") { dismiss() }
            }.padding(30)
        }.presentationDetents([.medium, .large])
    }
}
