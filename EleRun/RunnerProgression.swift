import Foundation

struct RunnerActivity {
    private var values: [RunnerMetric: Int] = [:]
    private(set) var distanceKM: Double = 0
    subscript(_ metric: RunnerMetric) -> Int { values[metric, default: 0] }

    init(workouts: [WorkoutRecord], now: Date = Date(), calendar: Calendar = .current) {
        let runs = workouts.filter { $0.seconds.isFinite && $0.seconds >= 600 && $0.date <= now }
        let days = Set(runs.map { calendar.startOfDay(for: $0.date) }).sorted()
        let rewardWeeks = RewardWeeks(calendar: calendar)
        let weeks = Dictionary(grouping: days) { rewardWeeks.start(of: $0) }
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
            let adjacent = previous.map { rewardWeeks.follows(week, after: $0) } ?? false
            streak = adjacent ? streak + 1 : 1
            best = max(best, streak)
            previous = week
        }
        values[.streak] = best
    }

    func qualifies(_ item: RunnerReward) -> Bool {
        item.unlockRequirements.allSatisfy { self[$0.metric] >= $0.target }
    }
    func progress(_ item: RunnerReward) -> Double {
        item.unlockRequirements.map {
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
    var celebratedThemes: [String]?
    // Optional to preserve existing journals and separately colored gear.
    var gearColors: [String: UInt32]?
    var earnedOptions: [String]?
    var body: RunnerBody?

    func owns(_ item: RunnerReward) -> Bool {
        if item.starter { return true }
        if RunnerUnlockPath.step(item.id) != nil { return hasUnlocked(item.id) }
        return earned.contains(item.id)
    }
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
        var vault = state.runnerVault ?? migrate(state)
        let days = RunnerActivity(workouts: state.workouts)[.workouts]
        // Grant a prefix, never isolated later steps. Reads and autosaves cannot add credits.
        for step in RunnerUnlockPath.all {
            if vault.hasRecorded(step) { continue }
            guard days >= step.activityDays else { break }
            vault.record(step)
        }
        vault.trackedID = RunnerUnlockPath.next(in: vault)?.id
        // Older journals start quietly: only future colorways receive a new reveal.
        if vault.celebratedThemes == nil {
            vault.celebratedThemes = AppColorway.all.filter { vault.owns($0) }.map(\.id)
        }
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

/// `RunnerVault.synchronized` and `RunnerActivity` for one saved state. Building them walks every
/// workout with many calendar calls, so the store keeps them until the workouts, saved vault,
/// preferences or day change; reading them in views and tiles is then cheap.
struct RunnerCache {
    let workouts: [WorkoutRecord]
    let saved: RunnerVault?
    let preferences: RunnerPreferences?
    let date: Date
    let vault: RunnerVault
    let activity: RunnerActivity

    init(_ state: SavedState, date: Date) {
        workouts = state.workouts
        saved = state.runnerVault
        preferences = state.preferences
        self.date = date
        vault = RunnerVault.synchronized(state)
        activity = RunnerActivity(workouts: state.workouts)
    }

    /// Unchanged arrays share storage, so this is quick when nothing changed.
    func matches(_ state: SavedState, date: Date) -> Bool {
        date == self.date && state.workouts == workouts && state.runnerVault == saved && state.preferences == preferences
    }
}

extension EleRunStore {
    private var runner: RunnerCache {
        if let cache = runnerCache, cache.matches(state, date: currentDate) { return cache }
        let cache = RunnerCache(state, date: currentDate)
        runnerCache = cache
        return cache
    }
    var runnerVault: RunnerVault { runner.vault }
    var runnerActivity: RunnerActivity { runner.activity }
    var nextRunnerUnlock: RunnerUnlockStep? { RunnerUnlockPath.next(in: runnerVault) }
    var nextRunnerReward: RunnerReward? {
        guard let step = nextRunnerUnlock, step.kind == .piece else { return nil }
        return RunnerCatalog.item(step.id)
    }
}

/// Mountains accompany existing reward steps. No new currency or unlock state.
enum MountainRange: String, CaseIterable, Identifiable, Sendable {
    case ember, pine, canyon, glacier
    var id: String { rawValue }
    var name: String {
        switch self {
        case .ember: "Ember Peaks"
        case .pine: "Pine Pass"
        case .canyon: "Copper Canyon"
        case .glacier: "Glacier Ridge"
        }
    }
    var step: Int {
        switch self {
        case .ember: 0
        case .pine: 1
        case .canyon: 3
        case .glacier: 7
        }
    }
    var unlock: RunnerUnlockStep? { RunnerUnlockPath.all.first { $0.number == step } }
    func available(in vault: RunnerVault) -> Bool {
        if self == .ember { return true }
        guard let unlock else { return false }
        return vault.hasUnlocked(unlock.id)
    }
    static func selection(_ id: String?, vault: RunnerVault, isDemo: Bool) -> Self {
        guard !isDemo, let id, let range = Self(rawValue: id), range.available(in: vault) else { return .ember }
        return range
    }
}

extension EleRunStore {
    var mountain: MountainRange {
        .selection(preferences.mountainID, vault: runnerVault, isDemo: state.isDemo)
    }
    func chooseMountain(_ range: MountainRange) {
        guard !state.isDemo, range.available(in: runnerVault), range != mountain else { return }
        var next = preferences
        next.mountainID = range.rawValue
        setPreferences(next)
    }
}
