import Foundation

struct RunnerActivity {
    private var values: [RunnerMetric: Int] = [:]
    private(set) var distanceKM: Double = 0
    subscript(_ metric: RunnerMetric) -> Int { values[metric, default: 0] }

    init(workouts: [WorkoutRecord], now: Date = Date(), calendar: Calendar = .current) {
        let runs = workouts.filter { $0.seconds.isFinite && $0.seconds >= 600 && $0.date <= now }
        let days = Set(runs.map { calendar.startOfDay(for: $0.date) }).sorted()
        let weeks = Dictionary(grouping: days) {
            calendar.dateInterval(of: .weekOfYear, for: $0)?.start ?? $0
        }
        values[.workouts] = days.count
        let km = runs.compactMap(\.distanceKM).filter { $0.isFinite && $0 > 0 }.reduce(0, +)
        distanceKM = km
        values[.distance] = Int(min(km, Double(Int.max / 2)))
        values[.weeks] = weeks.count
        values[.months] = Set(days.compactMap { calendar.dateInterval(of: .month, for: $0)?.start }).count
        values[.dawn] = Set(runs.filter { (5..<9).contains(calendar.component(.hour, from: $0.date)) }
            .map { calendar.startOfDay(for: $0.date) }).count
        values[.evening] = Set(runs.filter { calendar.component(.hour, from: $0.date) >= 20 }
            .map { calendar.startOfDay(for: $0.date) }).count
        values[.weekends] = days.filter { calendar.isDateInWeekend($0) }.count
        values[.comeback] = zip(days, days.dropFirst()).filter {
            (calendar.dateComponents([.day], from: $0.0, to: $0.1).day ?? 0) >= 14
        }.count
        let consistentWeeks = weeks.filter { $0.value.count >= 2 }.keys.sorted()
        var best = 0
        var streak = 0
        var previous: Date?
        for week in consistentWeeks {
            let adjacent = previous.flatMap { calendar.date(byAdding: .weekOfYear, value: 1, to: $0) } == week
            streak = adjacent ? streak + 1 : 1
            best = max(best, streak)
            previous = week
        }
        values[.streak] = best
    }

    func qualifies(_ item: RunnerReward) -> Bool {
        item.requirements.allSatisfy { self[$0.metric] >= $0.target }
    }
    func progress(_ item: RunnerReward) -> Double {
        item.requirements.map {
            let current = $0.metric == .distance ? distanceKM : Double(self[$0.metric])
            return min(1, current / Double(max(1, $0.target)))
        }.min() ?? 1
    }
}

struct RunnerVault: Codable, Equatable {
    var earned: [String] = []
    var acknowledged: [String] = []
    var equipped: [String: String] = [:]
    var trackedID: String?
    var soundEnabled = true
    var poseID: String?
    var earnedPoses: [String]?
    var earnedThemes: [String]?
    // Optional to preserve existing journals and separately colored gear.
    var gearColors: [String: UInt32]?

    func owns(_ item: RunnerReward) -> Bool { item.starter || earned.contains(item.id) }
    func selection(_ slot: RunnerSlot) -> RunnerReward {
        if let id = equipped[slot.rawValue], let item = RunnerCatalog.item(id), owns(item) { return item }
        return RunnerCatalog.base(slot)
    }
    var pending: [RunnerReward] {
        RunnerCatalog.all.filter { !$0.starter && owns($0) && !acknowledged.contains($0.id) }
    }
    var tier: RunnerTier {
        RunnerCatalog.all.filter { owns($0) }.map(\.tier).max(by: { $0.rawValue < $1.rawValue }) ?? .foundation
    }
    var ownedCount: Int { RunnerCatalog.all.filter { owns($0) }.count }

    static func synchronized(_ state: SavedState) -> RunnerVault {
        let activity = RunnerActivity(workouts: state.workouts)
        var vault = state.runnerVault ?? migrate(state)
        for item in RunnerCatalog.all where activity.qualifies(item) && !vault.earned.contains(item.id) {
            vault.earned.append(item.id)
        }
        let level = RewardJourney.level(RewardJourney.xp(workouts: state.workouts, checkIns: state.checkIns))
        let longest = state.workouts.filter { $0.date <= .now }.compactMap(\.distanceKM).max() ?? 0
        let poses = RunnerPose.all.filter { $0.requires5K ? longest >= 5 : level >= $0.level }.map(\.id)
        let themes = AppColorway.all.filter { level >= $0.level }.map(\.id)
        vault.earnedPoses = Array(Set((vault.earnedPoses ?? []) + poses)).sorted()
        vault.earnedThemes = Array(Set((vault.earnedThemes ?? []) + themes + [state.preferences?.appTheme ?? "Ember"])).sorted()
        return vault
    }

    private static func migrate(_ state: SavedState) -> RunnerVault {
        var vault = RunnerVault()
        let preferences = state.preferences ?? RunnerPreferences()
        let colors = ["Stone": "stone", "Ember": "ember", "Ocean": "cobalt", "Mint": "moss", "Rose": "rose", "Violet": "prism", "Gold": "gold"]
        let heads = ["Nothing": "none", "Sweatband": "band", "Mint headband": "mint", "Crown": "laurel"]
        let eyes = ["Nothing": "none", "Aviators": "copper", "Sport shades": "smoke"]
        let effects = ["Ember": "ember", "Sunrise": "gold", "Ocean": "cobalt", "Forest": "moss", "Rose": "copper", "Twilight": "violet"]
        // Preserve actual old selections. Do not give a fresh profile the old default glow as a rare reward.
        if state.preferences != nil {
            vault.equipped[RunnerSlot.finish.rawValue] = "finish-\(colors[preferences.runnerColor] ?? "stone")"
            vault.equipped[RunnerSlot.headwear.rawValue] = "headwear-\(heads[preferences.headwear] ?? "band")"
            vault.equipped[RunnerSlot.eyewear.rawValue] = "eyewear-\(eyes[preferences.eyewear] ?? "none")"
            vault.equipped[RunnerSlot.effect.rawValue] = "effect-\(effects[preferences.appTheme] ?? "none")"
        }
        vault.earned = Array(Set(vault.equipped.values)).sorted()
        vault.acknowledged = vault.earned
        return vault
    }
}

extension EleRunStore {
    var runnerVault: RunnerVault { RunnerVault.synchronized(state) }
    var runnerActivity: RunnerActivity { RunnerActivity(workouts: state.workouts) }
    var nextRunnerReward: RunnerReward? {
        let vault = runnerVault
        if let id = vault.trackedID, let tracked = RunnerCatalog.all.first(where: { $0.id == id }), !vault.owns(tracked) { return tracked }
        let activity = runnerActivity
        return RunnerCatalog.all.filter { !vault.owns($0) }.sorted {
            let left = activity.progress($0)
            let right = activity.progress($1)
            if left != right { return left > right }
            if $0.tier != $1.tier { return $0.tier.rawValue < $1.tier.rawValue }
            return $0.id < $1.id
        }.first
    }
}
