import SwiftUI

/// The original Rork level curve and Spark-to-Solar journey, applied to the local journal.
enum RewardJourney {
    static let names = [
        "Lacing Up", "First Steps", "Warming Up", "Finding Your Rhythm", "Finding Your Stride",
        "Steady Engine", "Going Strong", "Strong Heart", "Going the Distance", "Endurance Mode",
        "Seasoned Runner", "Built to Last", "Road Regular", "Heart Keeper", "Second Wind",
        "Trailblazer", "All Weather", "Mile Collector", "Deep Engine", "Heart of Oak",
        "Quiet Power", "Long Haul", "Unshakable", "Ageless", "Lionheart",
        "Iron Heart", "Distance Sage", "Evergreen", "Living Proof", "Legend"
    ]
    static let thresholds = (1...30).map { n in
        n == 1 ? 0 : Int((120 * pow(Double(n - 1), 1.95) / 50).rounded()) * 50
    }

    static func xp(workouts: [WorkoutRecord], checkIns: [WeeklyCheckIn], now: Date = .now) -> Int {
        let calendar = Calendar.current
        let saved = workouts.filter { $0.date <= now && $0.seconds.isFinite && $0.seconds > 0 }
        let weeks = Dictionary(grouping: saved) { calendar.dateInterval(of: .weekOfYear, for: $0.date)?.start ?? $0.date }
        let heart = weeks.values.reduce(0) { sum, runs in
            let minutes = runs.reduce(0.0) { $0 + max(0, $1.heartMinutes) }
            return sum + Int(min(300, minutes)) * 5
        }
        // A single daily participation bonus avoids rewarding repeated short entries.
        let days = Set(saved.filter { $0.seconds >= 600 }.map { calendar.startOfDay(for: $0.date) })
        let checkWeeks = Set(checkIns.filter { $0.date <= now }.compactMap {
            calendar.dateInterval(of: .weekOfYear, for: $0.date)?.start
        })
        return heart + days.count * 25 + checkWeeks.count * 40
    }

    static func level(_ xp: Int) -> Int { (thresholds.lastIndex { xp >= $0 } ?? 0) + 1 }
    static func progress(_ xp: Int) -> LevelJourney {
        let level = level(xp)
        return LevelJourney(level: level, name: names[level - 1], floor: thresholds[level - 1],
                            next: level < thresholds.count ? thresholds[level] : nil, xp: xp)
    }

    static let tiers: [JourneyTier] = [
        .init(index: 0, name: "Spark", hex: 0xEDE6D6, edge: 0xBDB4A0, hours: 0, miles: 0, blurb: "Every runner starts here."),
        .init(index: 1, name: "Ember", hex: 0xFF6A2B, edge: 0xC73E0A, hours: 5, miles: 15, blurb: "The fire’s lit."),
        .init(index: 2, name: "Pulse", hex: 0xE5243B, edge: 0x9C1022, hours: 15, miles: 40, blurb: "Finding your rhythm."),
        .init(index: 3, name: "Tide", hex: 0x2F7BFF, edge: 0x1446B8, hours: 40, miles: 100, blurb: "Steady, like the sea."),
        .init(index: 4, name: "Summit", hex: 0x8E5CF5, edge: 0x5631B5, hours: 100, miles: 250, blurb: "You’ve climbed a long way."),
        .init(index: 5, name: "Aurora", hex: 0x19C3B1, edge: 0x0B7F73, hours: 200, miles: 500, blurb: "Rare air."),
        .init(index: 6, name: "Obsidian", hex: 0x1C1C20, edge: 0xFF5A1F, hours: 400, miles: 1000, blurb: "Forged over years."),
        .init(index: 7, name: "Solar", hex: 0xF5B627, edge: 0xB57A06, hours: 750, miles: 2000, blurb: "A remarkable journey.")
    ]

    static func tierProgress(workouts: [WorkoutRecord]) -> TierJourney {
        let runs = workouts.filter { $0.date <= .now && $0.seconds.isFinite && $0.seconds > 0 }
        let hours = runs.reduce(0) { $0 + $1.seconds } / 3600
        let miles = runs.reduce(0) { $0 + max(0, $1.distanceKM ?? 0) } / 1.609344
        let current = tiers.last { hours >= $0.hours || miles >= $0.miles } ?? tiers[0]
        let next = current.index + 1 < tiers.count ? tiers[current.index + 1] : nil
        let fraction = next.map {
            max((hours - current.hours) / ($0.hours - current.hours),
                (miles - current.miles) / ($0.miles - current.miles))
        } ?? 1
        return TierJourney(tier: current, next: next, fraction: min(1, max(0, fraction)), hours: hours, miles: miles)
    }
}

struct LevelJourney {
    let level: Int
    let name: String
    let floor: Int
    let next: Int?
    let xp: Int
    var fraction: Double { next.map { min(1, max(0, Double(xp - floor) / Double($0 - floor))) } ?? 1 }
    var remaining: String { next.map { "\(max(0, $0 - xp)) XP to go" } ?? "Top level" }
    var caption: String { next.map { "\(xp.formatted()) / \($0.formatted()) XP to Level \(level + 1)" } ?? "\(xp.formatted()) XP · Top level" }
}

struct JourneyTier: Identifiable {
    let index: Int
    let name: String
    let hex: UInt32
    let edge: UInt32
    let hours: Double
    let miles: Double
    let blurb: String
    var id: Int { index }
    var color: Color { Color(hex: hex) }
}

struct TierJourney {
    let tier: JourneyTier
    let next: JourneyTier?
    let fraction: Double
    let hours: Double
    let miles: Double
}

extension EleRunStore {
    var levelJourney: LevelJourney { RewardJourney.progress(totalXP) }
    var tierJourney: TierJourney { RewardJourney.tierProgress(workouts: workouts) }
}
