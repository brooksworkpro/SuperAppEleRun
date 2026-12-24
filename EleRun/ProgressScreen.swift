import SwiftUI

struct AwardsView: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var filter = "All"
    @State private var colorway: AppColorway?
    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 12), count: typeSize >= .accessibility3 ? 1 : typeSize.isAccessibilitySize ? 2 : 3)
    }
    var body: some View {
        let badges = RunBadge.badges(store: store)
        let filtered = filter == "All" ? badges : badges.filter { $0.category == filter }
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: RunStyle.sectionSpacing) {
                    header(badges)
                    runnerCard
                    ExpeditionLink()
                    MountainCollectionLink()
                    tierCard
                    filters
                    LazyVGrid(columns: columns, spacing: 26) {
                        ForEach(filtered) { badgeButton($0) }
                    }
                    if filtered.isEmpty {
                        ContentUnavailableView("More to look forward to", systemImage: "medal", description: Text("Your saved activities will appear here as milestones."))
                    }
                }.padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 30)
                    .background(alignment: .top) { AmbientGlow() }
            }.emberScreen().toolbar(.hidden, for: .navigationBar)
                .onAppear { if colorway == nil { colorway = store.claimNewColorway() } }
                .fullScreenCover(item: $colorway) { ColorwayMoment(theme: $0) }
        }
    }
    private func header(_ badges: [RunBadge]) -> some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
        return layout {
            Text("Awards").font(RunType.largeTitle)
            if !typeSize.isAccessibilitySize { Spacer() }
            (Text("\(badges.filter(\.earned).count)").foregroundColor(RunStyle.primaryText).fontWeight(.semibold)
             + Text(" of \(badges.count) earned\(store.state.isDemo ? " · sample journey" : "")").foregroundColor(RunStyle.secondaryText))
                .font(.subheadline).monospacedDigit()
        }
    }
    private var nextUnlockText: String {
        guard let next = store.nextRunnerUnlock else { return "Every piece unlocked" }
        let remainingDays = max(0, next.activityDays - store.runnerActivity[.workouts])
        return "\(next.name) in \(remainingDays) activity day\(remainingDays == 1 ? "" : "s")"
    }
    private var runnerCard: some View {
        NavigationLink { RunnerCustomizer() } label: {
            VStack(alignment: .leading, spacing: 16) {
                RunnerStage(interactive: false).frame(height: 250).frame(maxWidth: .infinity).background(RunnerStageGlow()).allowsHitTesting(false)
                AdaptiveRow {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Level \(store.level)").font(.subheadline.weight(.semibold)).foregroundStyle(RunStyle.accentText)
                        Text(store.levelName).font(.title2.bold())
                    }
                    Spacer(minLength: 8)
                    Text("Customize").font(.footnote.weight(.semibold)).padding(.horizontal, 12).frame(minHeight: 32)
                        .background(RunStyle.elevated, in: Capsule())
                }
                JourneyBar(fraction: store.levelJourney.fraction, colors: [RunStyle.orange, RunStyle.accentText, RunStyle.goal])
                    .shadow(color: RunStyle.orange.opacity(0.35), radius: 8)
                ViewThatFits(in: .horizontal) {
                    HStack { Text(nextUnlockText); Spacer(); Text(levelProgress) }
                    VStack(alignment: .leading, spacing: 6) { Text(nextUnlockText); Text(levelProgress) }
                }.font(.caption).foregroundStyle(RunStyle.secondaryText)
            }.padding(20).background {
                RoundedRectangle(cornerRadius: 28).fill(RunStyle.surface)
                    .overlay(RoundedRectangle(cornerRadius: 28).fill(LinearGradient(stops: [.init(color: RunStyle.orange.opacity(0.14), location: 0), .init(color: .clear, location: 0.55)], startPoint: .top, endPoint: .bottom)))
            }.overlay(RoundedRectangle(cornerRadius: 28).strokeBorder(.white.opacity(0.08), lineWidth: 1))
        }.buttonStyle(.feedbackPlain).foregroundStyle(RunStyle.primaryText)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Your runner. Level \(store.level), \(store.levelName). \(nextUnlockText). Customize.")
            .accessibilityIdentifier("awards.yourRunner")
    }
    private var levelProgress: String {
        store.levelJourney.next == nil ? "Top level" : "\(Int(store.levelJourney.fraction * 100))% to Level \(store.level + 1)"
    }
    private var tierCard: some View {
        let journey = store.tierJourney
        return NavigationLink { TierScreen() } label: {
            HStack(spacing: 16) {
                TierEmblem(tier: journey.tier).frame(width: 64, height: 64)
                    .background(Circle().fill(journey.tier.color.opacity(0.2)).blur(radius: 15))
                VStack(alignment: .leading, spacing: 12) {
                    AdaptiveRow {
                        Text("\(journey.tier.name) tier").font(.headline)
                        Spacer(minLength: 0)
                        if let next = journey.next { Text("Next: \(next.name)").font(.caption).foregroundStyle(RunStyle.secondaryText) }
                    }
                    JourneyBar(fraction: journey.fraction, colors: [journey.tier.color])
                    Text(tierProgress(journey)).font(.caption).foregroundStyle(RunStyle.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }.runCard()
        }.buttonStyle(.feedbackPlain).foregroundStyle(RunStyle.primaryText).accessibilityIdentifier("awards.yourTier")
    }
    private func tierProgress(_ journey: TierJourney) -> String {
        guard let next = journey.next else { return "The top tier" }
        let units = store.preferences.units
        let distance = units.distanceValue(journey.miles * 1.609344)
        let goal = units.distanceValue(next.miles * 1.609344)
        return "\(Int(floor(journey.hours))) of \(Int(next.hours)) hours, or \(Int(floor(distance))) of \(Int(floor(goal))) \(units == .imperial ? "miles" : "km")"
    }
    private var filters: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(["All", "Distance", "Holidays", "Heart", "Comebacks", "Consistency"], id: \.self) { category in
                    Button { filter = category } label: { Chip(title: category, selected: filter == category) }
                        .buttonStyle(.feedbackPlain).accessibilityAddTraits(filter == category ? .isSelected : [])
                }
            }
        }
    }
    private func badgeButton(_ badge: RunBadge) -> some View {
        NavigationLink { BadgeDetail(badge: badge) } label: {
            VStack(spacing: 8) {
                BadgeEmblem(badge: badge).frame(width: 84, height: 84)
                Text(badge.title).font(.footnote.weight(.semibold)).multilineTextAlignment(.center)
                    .foregroundStyle(badge.earned ? RunStyle.primaryText : RunStyle.tertiaryText).frame(minHeight: 34, alignment: .top)
                Text(badge.caption.isEmpty ? " " : badge.caption).font(.caption).foregroundStyle(RunStyle.tertiaryText)
                    .lineLimit(1).minimumScaleFactor(0.7).frame(minHeight: 16)
            }.frame(maxWidth: .infinity)
        }.buttonStyle(.feedbackPlain)
            .accessibilityLabel("\(badge.title), \(badge.earned ? "earned" : "locked"), \(badge.caption). View requirements.")
    }
}

struct JourneyBar: View {
    let fraction: Double
    let colors: [Color]
    var body: some View {
        GeometryReader { geo in
            Capsule().fill(RunStyle.elevated)
                .overlay(alignment: .leading) {
                    Capsule().fill(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
                        .frame(width: geo.size.width * min(1, max(0, fraction)))
                }
        }.frame(height: 6).accessibilityHidden(true)
    }
}

struct BadgeDetail: View {
    let badge: RunBadge
    var body: some View {
        ScrollView {
            VStack(spacing: RunStyle.sectionSpacing) {
                BadgeEmblem(badge: badge).frame(width: 220, height: 220).padding(.vertical, 24)
                VStack(spacing: 12) {
                    Eyebrow(text: badge.category)
                    Text(badge.title).font(.title.bold()).multilineTextAlignment(.center)
                    Text(badge.requirement).font(.body).foregroundStyle(RunStyle.secondaryText).multilineTextAlignment(.center).lineSpacing(4)
                    if !badge.detailCaption.isEmpty { Text(badge.detailCaption).font(.subheadline).foregroundStyle(RunStyle.tertiaryText) }
                    Label(badge.earned ? "Achievement earned" : "Not yet. You’ll get there.", systemImage: badge.earned ? "checkmark.seal.fill" : "lock.fill")
                        .font(RunType.subheadline).foregroundStyle(RunStyle.secondaryText).padding(.top, Space.x8)
                }
            }.padding(24)
        }.emberScreen().navigationTitle("Award").navigationBarTitleDisplayMode(.inline).toolbar(.visible, for: .navigationBar)
    }
}
