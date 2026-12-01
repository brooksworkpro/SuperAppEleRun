import SwiftUI

struct ProgressViewScreen: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @State private var selectedWorkout: WorkoutRecord?
    @State private var profileSheet = false
    @State private var fitnessSheet = false
    @State private var selectedBadge: RunBadge?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    header
                    if store.state.isDemo { DemoBanner { profileSheet = true } }
                    levelCard
                    FitnessTrendCard { fitnessSheet = true }
                    achievements
                    journal
                }.padding(22).padding(.bottom, 20)
            }
            .background(RunStyle.canvas(scheme)).toolbar(.hidden, for: .navigationBar)
            .sheet(item: $selectedWorkout) { WorkoutEditor(record: $0) }
            .sheet(isPresented: $profileSheet) { ProfileEditor(startFresh: true) }
            .sheet(isPresented: $fitnessSheet) { FitnessView() }
            .sheet(item: $selectedBadge) { badge in BadgeDetail(badge: badge) }
        }
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 7) {
                Eyebrow(text: "Your journey")
                Text("Look how far\nyou've come.").font(.system(.largeTitle, design: .rounded, weight: .bold)).tracking(-1)
            }
            Spacer()
            Button {
                selectedWorkout = WorkoutRecord(date: Date(), title: "Walk & jog", seconds: 1200, effort: .moderate)
            } label: {
                Image(systemName: "plus").font(.title3.bold()).foregroundStyle(RunStyle.orange)
                    .frame(width: 48, height: 48).background(RunStyle.orange.opacity(0.10), in: Circle())
            }.accessibilityLabel("Log a workout")
        }
    }

    private var levelCard: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 15) {
                Image(systemName: "bolt.shield.fill").font(.system(size: 45)).foregroundStyle(RunStyle.orange)
                VStack(alignment: .leading, spacing: 4) {
                    Eyebrow(text: "Level \(store.level) · \(levelName)")
                    Text("Built by showing up.").font(.title3.bold())
                }
                Spacer()
            }
            SwiftUI.ProgressView(value: Double(store.totalXP % 500), total: 500).tint(RunStyle.orange)
            HStack {
                Text("\(store.totalXP) lifetime XP")
                Spacer()
                Text("\(500 - store.totalXP % 500) to level \(store.level + 1)")
            }.font(.caption).foregroundStyle(.secondary)
            HStack {
                MetricTile(title: "Distance", value: String(format: "%.1f", store.totalKM), unit: "kilometers logged")
                MetricTile(title: "Sessions", value: "\(store.workouts.count)", unit: "times you showed up")
            }
            Text("5 XP per active minute. No speed bonuses. Your recovery matters more than a streak.")
                .font(.caption2).foregroundStyle(.secondary)
        }.runCard()
    }
    private var levelName: String {
        if store.level >= 10 { return "Heart hero" }
        if store.level >= 5 { return "Steady strider" }
        return "Spark starter"
    }

    private var achievements: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeading(title: "Little wins. Big meaning.")
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                ForEach(RunBadge.badges(store: store)) { badge in
                    Button { selectedBadge = badge } label: {
                        VStack(spacing: 10) {
                            BadgeEmblem(badge: badge).frame(width: 62, height: 68)
                            Text(badge.title).font(.caption.weight(.semibold)).lineLimit(2).multilineTextAlignment(.center)
                            Text(badge.earned ? "EARNED" : "NEXT UP").font(.system(size: 8, weight: .medium, design: .monospaced))
                                .tracking(1).foregroundStyle(.secondary)
                        }.frame(maxWidth: .infinity, minHeight: 135).padding(.vertical, 10)
                            .background(RunStyle.card(scheme), in: RoundedRectangle(cornerRadius: 20))
                    }.buttonStyle(.plain)
                }
            }
        }
    }

    private var journal: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeading(title: "Your activity journal", detail: "TAP TO EDIT")
            if store.workouts.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    Image(systemName: "shoeprints.fill").font(.title).foregroundStyle(RunStyle.orange)
                    Text("Your first step goes here.").font(.headline)
                    Text("Start a timer workout on Today, or use + to log movement you've already done.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, alignment: .leading).runCard()
            }
            ForEach(store.workouts) { workout in
                Button { selectedWorkout = workout } label: { workoutRow(workout) }.buttonStyle(.plain)
            }
        }
    }
    private func workoutRow(_ workout: WorkoutRecord) -> some View {
        HStack(spacing: 14) {
            Image(systemName: workout.effort == .light ? "figure.walk" : "figure.run")
                .font(.title2).foregroundStyle(RunStyle.orange).frame(width: 40)
            VStack(alignment: .leading, spacing: 5) {
                Text(workout.title).font(.headline)
                Text(workout.date.formatted(.dateTime.month(.abbreviated).day()) + " · " + workout.effort.rawValue)
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 5) {
                Text(WorkoutRecord.clock(workout.seconds)).font(.subheadline.bold()).monospacedDigit()
                Text(workout.distanceKM.map { String(format: "%.2f km", $0) } ?? "No distance entered")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.tertiary)
        }.runCard()
    }
}

struct RunBadge: Identifiable {
    let id: String
    let title: String
    let symbol: String
    let shape: String
    let color: Color
    let earned: Bool
    let requirement: String
    @MainActor static func badges(store: EleRunStore) -> [RunBadge] {
        [
            RunBadge(id: "first", title: "First spark", symbol: "flame.fill", shape: "seal.fill", color: RunStyle.orange,
                earned: !store.workouts.isEmpty, requirement: "Save your first workout. Every journey begins somewhere."),
            RunBadge(id: "days", title: "Showing up", symbol: "sun.max.fill", shape: "hexagon.fill", color: RunStyle.purple,
                earned: store.activeDays >= 3, requirement: "Log activity on three different calendar days. They don't need to be consecutive."),
            RunBadge(id: "ten", title: "10 km club", symbol: "shoeprints.fill", shape: "diamond.fill", color: RunStyle.green,
                earned: store.totalKM >= 10, requirement: "Log 10 kilometers in total. Walked or jogged, they all count."),
            RunBadge(id: "five", title: "High five", symbol: "hand.raised.fill", shape: "circle.fill", color: RunStyle.blue,
                earned: store.workouts.count >= 5, requirement: "Save five workouts, at your own pace."),
            RunBadge(id: "fifty", title: "50 km explorer", symbol: "mountain.2.fill", shape: "hexagon.fill", color: Color(red: 1, green: 0.75, blue: 0.3),
                earned: store.totalKM >= 50, requirement: "Reach 50 kilometers across your saved workouts."),
            RunBadge(id: "week", title: "Heart builder", symbol: "heart.fill", shape: "seal.fill", color: Color(red: 1, green: 0.43, blue: 0.58),
                earned: store.weekMinutes >= 150, requirement: "Record 150 moderate-equivalent heart minutes in the current week. This badge reflects this week's total, not medical improvement.")
        ]
    }
}

struct BadgeEmblem: View {
    let badge: RunBadge
    var body: some View {
        ZStack {
            Image(systemName: badge.shape).resizable().scaledToFit()
                .foregroundStyle(badge.color.gradient).opacity(badge.earned ? 1 : 0.18)
            Image(systemName: badge.shape).resizable().scaledToFit().padding(6)
                .foregroundStyle(Color.black.opacity(badge.earned ? 0.16 : 0.1))
            Image(systemName: badge.symbol).font(.system(size: 23, weight: .semibold))
                .foregroundStyle(badge.earned ? Color.black.opacity(0.8) : badge.color)
        }.accessibilityHidden(true)
    }
}

struct BadgeDetail: View {
    @Environment(\.dismiss) private var dismiss
    let badge: RunBadge
    var body: some View {
        VStack(spacing: 20) {
            BadgeEmblem(badge: badge).frame(width: 110, height: 120)
            Eyebrow(text: badge.earned ? "You earned this" : "Your next little win")
            Text(badge.title).font(.largeTitle.bold())
            Text(badge.requirement).foregroundStyle(.secondary).multilineTextAlignment(.center)
            PrimaryButton(title: "Nice!", symbol: "checkmark") { dismiss() }
        }.padding(30).presentationDetents([.medium, .large])
    }
}
