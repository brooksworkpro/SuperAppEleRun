import SwiftUI

// Stable IDs are part of the on-device journal contract.
enum RunnerSlot: String, Codable, CaseIterable, Identifiable {
    case suit, shoes, headwear, eyewear, accessory, finish, effect
    var id: String { rawValue }
    var title: String {
        switch self {
        case .suit: "Apparel"
        case .shoes: "Footwear"
        case .headwear: "Headwear"
        case .eyewear: "Eyewear"
        case .accessory: "Equipment"
        case .finish: "Finishes"
        case .effect: "Effects"
        }
    }
    var symbol: String {
        switch self {
        case .suit: "tshirt"
        case .shoes: "shoe"
        case .headwear: "capsule"
        case .eyewear: "eyeglasses"
        case .accessory: "applewatch"
        case .finish: "circle.lefthalf.filled"
        case .effect: "wind"
        }
    }
}

enum RunnerTier: Int, Codable, CaseIterable, Identifiable {
    case foundation, studio, performance, signature, apex, legacy
    var id: Int { rawValue }
    var title: String { ["Essentials", "Milestone", "Milestone", "Signature", "Signature", "Legacy"][rawValue] }
    var numeral: String { ["I", "II", "III", "IV", "V", "VI"][rawValue] }
    var color: Color {
        switch self {
        case .foundation: Color(red: 0.63, green: 0.67, blue: 0.71)
        case .studio: Color(red: 0.62, green: 0.77, blue: 0.77)
        case .performance: Color(red: 0.48, green: 0.64, blue: 0.88)
        case .signature: Color(red: 0.72, green: 0.62, blue: 0.87)
        case .apex: Color(red: 0.85, green: 0.68, blue: 0.43)
        case .legacy: Color(red: 0.95, green: 0.76, blue: 0.56)
        }
    }
}

enum RunnerMetric: String, Codable {
    case workouts, distance, weeks, streak, months, dawn, evening, weekends, comeback
    func unit(_ units: RunUnits) -> String {
        switch self {
        case .workouts: "activity days"
        case .distance: "\(units.distanceSymbol) saved"
        case .weeks: "active weeks"
        case .streak: "consecutive two-day weeks"
        case .months: "active months"
        case .dawn: "morning workout days"
        case .evening: "evening workout days"
        case .weekends: "weekend workout days"
        case .comeback: "return after a 14-day break"
        }
    }
}

struct RunnerRequirement: Codable, Equatable {
    let metric: RunnerMetric
    let target: Int
    func label(units: RunUnits) -> String {
        metric == .distance ? "\(units.milestoneDistance(Double(target))) saved" : "\(target.formatted()) \(metric.unit(units))"
    }
}

struct RunnerReward: Identifiable, Equatable {
    let id: String
    let name: String
    let slot: RunnerSlot
    let tier: RunnerTier
    let palette: String
    let design: Int
    let requirements: [RunnerRequirement]
    var unlockRequirements: [RunnerRequirement] {
        if let step = RunnerUnlockPath.step(id) { return [.init(metric: .workouts, target: step.activityDays)] }
        return requirements
    }
    var starter: Bool { RunnerUnlockPath.starterIDs.contains(id) }
    var color: Color { Color(uiColor: RunnerPalette.color(palette)) }
    var description: String {
        switch slot {
        case .suit: "Athletic layer from your earlier collection."
        case .shoes: "Shoes with \(palette.lowercased()) accents."
        case .headwear: "Headwear in \(palette.lowercased())."
        case .eyewear: "Eyewear with a \(palette.lowercased()) tint."
        case .accessory: "Accessory in \(palette.lowercased())."
        case .finish: "Runner color: \(palette.lowercased())."
        case .effect: design == 0 ? "No trail or effect." : "Animated effect in \(palette.lowercased()). Change it in Colors. Follows Reduce Motion."
        }
    }
}

enum RunnerCatalog {
    // Retired definitions exist only to preserve already-earned journal IDs.
    private static let archivedCatalog: [RunnerReward] = {
        var result: [RunnerReward] = []
        func add(_ slot: RunnerSlot, _ code: String, _ name: String, _ tier: RunnerTier,
                 _ palette: String, _ design: Int, _ metric: RunnerMetric? = nil, _ target: Int = 0,
                 _ second: RunnerRequirement? = nil) {
            var requirements = metric.map { [RunnerRequirement(metric: $0, target: target)] } ?? []
            if let second { requirements.append(second) }
            result.append(RunnerReward(id: "\(slot.rawValue)-\(code)", name: name, slot: slot, tier: tier,
                                       palette: palette, design: design, requirements: requirements))
        }
        add(.suit, "core", "Core / Graphite", .foundation, "Graphite", 0)
        add(.suit, "ember", "Ember Stitch", .foundation, "Ember", 1, .workouts, 1)
        add(.suit, "slate", "Slate Compression", .studio, "Slate", 2, .workouts, 12)
        add(.suit, "alpine", "Alpine Shell", .studio, "Glacier", 3, .weeks, 6)
        add(.suit, "cobalt", "Cobalt Aero", .performance, "Cobalt", 1, .workouts, 40)
        add(.suit, "cinder", "Cinder Longline", .performance, "Ember", 2, .distance, 250)
        add(.suit, "nocturne", "Nocturne Shell", .signature, "Obsidian", 3, .months, 6)
        add(.suit, "porcelain", "Porcelain Race", .signature, "Porcelain", 4, .workouts, 150)
        add(.suit, "titanium", "Titanium / 01", .apex, "Titanium", 4, .weeks, 52)
        add(.suit, "aureate", "Aureate Edition", .legacy, "Champagne", 3, .weeks, 104, .init(metric: .workouts, target: 400))
        add(.suit, "archive", "Archive / Black", .legacy, "Obsidian", 4, .months, 36)

        add(.shoes, "core", "Pace / Graphite", .foundation, "Graphite", 0)
        add(.shoes, "ceramic", "Pace / Ceramic", .foundation, "Porcelain", 1, .workouts, 3)
        add(.shoes, "ember", "Ember Runner", .studio, "Ember", 2, .distance, 25)
        add(.shoes, "glacier", "Glacier Sole", .studio, "Glacier", 1, .weeks, 4)
        add(.shoes, "velocity", "Velocity / Cobalt", .performance, "Cobalt", 3, .workouts, 50)
        add(.shoes, "moss", "Terrain / Moss", .performance, "Moss", 2, .weekends, 24)
        add(.shoes, "violet", "Prism Carbon", .signature, "Amethyst", 3, .distance, 600)
        add(.shoes, "chrome", "Liquid Titanium", .signature, "Titanium", 4, .weeks, 32)
        add(.shoes, "apex", "Apex / Carbon", .apex, "Obsidian", 4, .workouts, 300)
        add(.shoes, "legacy", "Aureate Carbon", .legacy, "Champagne", 4, .distance, 3000, .init(metric: .weeks, target: 78))

        add(.headwear, "none", "Uncovered", .foundation, "Graphite", 0)
        add(.headwear, "band", "Core Band", .foundation, "Stone", 1)
        add(.headwear, "carbon", "Carbon Band", .studio, "Obsidian", 1, .workouts, 7)
        add(.headwear, "mint", "Mineral Band", .studio, "Moss", 1, .weeks, 3)
        add(.headwear, "visor", "Aero Visor", .performance, "Porcelain", 2, .distance, 100)
        add(.headwear, "cap", "Dawn Cap", .performance, "Slate", 3, .dawn, 15)
        add(.headwear, "thermal", "Thermal / Slate", .signature, "Slate", 4, .months, 6)
        add(.headwear, "titanium", "Titanium Band", .signature, "Titanium", 1, .streak, 16)
        add(.headwear, "laurel", "Laurel / Metal", .apex, "Champagne", 5, .workouts, 250)
        add(.headwear, "archive", "Archive Visor", .legacy, "Champagne", 2, .weeks, 104)

        add(.eyewear, "none", "Unfiltered", .foundation, "Graphite", 0)
        add(.eyewear, "smoke", "Smoke Optics", .studio, "Obsidian", 1, .distance, 15)
        add(.eyewear, "ice", "Ice / Clear", .studio, "Glacier", 2, .weeks, 5)
        add(.eyewear, "copper", "Copper Lens", .performance, "Copper", 1, .dawn, 10)
        add(.eyewear, "cobalt", "Cobalt Shield", .performance, "Cobalt", 3, .workouts, 60)
        add(.eyewear, "night", "Nightfall Lens", .signature, "Amethyst", 2, .evening, 30)
        add(.eyewear, "silver", "Silverline", .signature, "Titanium", 1, .streak, 20)
        add(.eyewear, "gold", "Aurum Shield", .apex, "Champagne", 3, .distance, 1500)
        add(.eyewear, "archive", "Archive Optics", .legacy, "Porcelain", 3, .months, 24)

        add(.accessory, "none", "Unencumbered", .foundation, "Graphite", 0)
        add(.accessory, "watch", "Chrono / Steel", .studio, "Titanium", 1, .workouts, 10)
        add(.accessory, "belt", "Utility / Slate", .studio, "Slate", 2, .distance, 50)
        add(.accessory, "wrap", "Recovery Wrap", .studio, "Stone", 3, .comeback, 1)
        add(.accessory, "gloves", "Thermal Gloves", .performance, "Obsidian", 4, .weeks, 12)
        add(.accessory, "vest", "Aero Vest", .performance, "Moss", 5, .streak, 8)
        add(.accessory, "chrono", "Chrono / Copper", .signature, "Copper", 1, .workouts, 125)
        add(.accessory, "pack", "Endurance Rig", .signature, "Slate", 6, .distance, 800)
        add(.accessory, "platinum", "Chrono / Platinum", .apex, "Porcelain", 1, .streak, 40)
        add(.accessory, "legacy", "Chrono / Aureate", .legacy, "Champagne", 1, .months, 30)

        add(.finish, "stone", "Stone Ceramic", .foundation, "Stone", 0)
        add(.finish, "ember", "Ember Alloy", .studio, "Ember", 1, .distance, 10)
        add(.finish, "glacier", "Glacier Ceramic", .studio, "Glacier", 0, .workouts, 15)
        add(.finish, "moss", "Mineral / Green", .performance, "Moss", 0, .weeks, 10)
        add(.finish, "cobalt", "Cobalt Alloy", .performance, "Cobalt", 1, .distance, 200)
        add(.finish, "rose", "Rose Titanium", .signature, "Copper", 1, .workouts, 100)
        add(.finish, "prism", "Amethyst Satin", .signature, "Amethyst", 1, .months, 9)
        add(.finish, "silver", "Brushed Titanium", .apex, "Titanium", 2, .distance, 1200)
        add(.finish, "gold", "Champagne Alloy", .apex, "Champagne", 2, .weeks, 60)
        add(.finish, "onyx", "Obsidian / Archive", .legacy, "Obsidian", 2, .months, 24)

        add(.effect, "none", "Pure Motion", .foundation, "Graphite", 0)
        add(.effect, "ember", "Ember Trace", .studio, "Ember", 1, .workouts, 25)
        add(.effect, "glacier", "Glacier Wake", .performance, "Glacier", 2, .streak, 6)
        add(.effect, "moss", "Mineral Trace", .performance, "Moss", 1, .weekends, 30)
        add(.effect, "cobalt", "Cobalt Contour", .signature, "Cobalt", 3, .distance, 500)
        add(.effect, "violet", "Prism Wake", .signature, "Amethyst", 2, .weeks, 26)
        add(.effect, "copper", "Copper Pulse", .apex, "Copper", 4, .workouts, 200)
        add(.effect, "silver", "Platinum Contour", .apex, "Titanium", 3, .streak, 52)
        add(.effect, "gold", "Aureate Signature", .legacy, "Champagne", 4, .weeks, 104, .init(metric: .distance, target: 2000))
        add(.effect, "archive", "Archive / Ion", .legacy, "Porcelain", 5, .months, 36, .init(metric: .workouts, target: 600))
        return result
    }()
    static let all: [RunnerReward] = {
        let collection: [(String, String)] = [
            ("headwear-none", "Nothing"), ("headwear-band", "Sweatband"),
            ("headwear-carbon", "Carbon band"), ("headwear-visor", "Beanie"), ("headwear-cap", "Everyday cap"),
            ("eyewear-none", "Nothing"), ("eyewear-smoke", "Sport shades"), ("eyewear-ice", "Round frames"),
            ("eyewear-copper", "Aviators"), ("eyewear-cobalt", "Wraparound"),
            ("eyewear-night", "Night rounds"), ("eyewear-silver", "Silverline"), ("eyewear-gold", "Golden shield"),
            ("shoes-core", "Classic"), ("shoes-ceramic", "Porcelain"), ("shoes-ember", "Road runners"),
            ("shoes-glacier", "Low tops"), ("shoes-velocity", "Race shoes"), ("shoes-moss", "Trail shoes"),
            ("shoes-violet", "Prism racers"), ("shoes-chrome", "High tops"), ("shoes-apex", "Carbon runners"),
            ("shoes-legacy", "Golden"),
            ("effect-none", "Nothing"), ("effect-ember", "Ember ribbon"), ("effect-glacier", "Glacier dust"),
            ("effect-moss", "Mint breeze"), ("effect-cobalt", "Ocean current"), ("effect-violet", "Violet stardust"),
            ("effect-copper", "Rose pulse"), ("effect-silver", "Silver slipstream"), ("effect-gold", "Golden ripple"),
            ("effect-archive", "Ion orbit")
        ]
        var items = collection.compactMap { id, name -> RunnerReward? in
            guard let original = archivedCatalog.first(where: { $0.id == id }) else { return nil }
            return RunnerReward(id: id, name: name, slot: original.slot, tier: original.tier,
                                palette: id == "headwear-band" ? "Ember" : original.palette, design: original.design, requirements: original.requirements)
        }
        for color in RunnerSolidColor.all {
            let original = archivedCatalog.first { $0.id == color.id }
            items.append(RunnerReward(id: color.id, name: color.name, slot: .finish,
                tier: original?.tier ?? .foundation, palette: color.palette, design: 0,
                requirements: original?.requirements ?? []))
        }
        let extra: [(String, String, String, Int, Int)] = [
            ("fireflies", "Fireflies", "Champagne", 6, 3), ("comet", "Comet", "Glacier", 7, 10),
            ("petals", "Petal drift", "Copper", 8, 20), ("echo", "Echo", "Amethyst", 9, 40),
            ("spark", "Spark steps", "Ember", 10, 60), ("rain", "Quiet rain", "Cobalt", 11, 80),
            ("aurora", "Aurora", "Moss", 12, 120), ("constellation", "Constellation", "Titanium", 13, 180)
        ]
        for (code, name, palette, design, workouts) in extra {
            items.append(RunnerReward(id: "effect-\(code)", name: name, slot: .effect, tier: .studio,
                palette: palette, design: design, requirements: [.init(metric: .workouts, target: workouts)]))
        }
        return items
    }()
    /// Lookups run for every part of every runner frame, so they are indexed once.
    private static let byID: [String: RunnerReward] = {
        var index: [String: RunnerReward] = [:]
        // The first match wins, current catalog before archived, as a linear search would.
        for item in (all + archivedCatalog).reversed() { index[item.id] = item }
        return index
    }()
    private static let bases: [RunnerSlot: RunnerReward] = {
        var index: [RunnerSlot: RunnerReward] = [:]
        for slot in RunnerSlot.allCases {
            index[slot] = slot == .headwear ? byID["headwear-band"]
                : all.first { $0.slot == slot && $0.starter } ?? archivedCatalog.first { $0.slot == slot && $0.starter }
        }
        return index
    }()
    static func item(_ id: String) -> RunnerReward? { byID[id] }
    static func base(_ slot: RunnerSlot) -> RunnerReward { bases[slot]! }
    static func savedPieces(in vault: RunnerVault) -> [RunnerReward] {
        archivedCatalog.filter { item in
            !item.starter && vault.owns(item) && !all.contains(where: { $0.id == item.id })
        }
    }
}
