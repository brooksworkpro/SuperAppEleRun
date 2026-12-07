import SwiftUI

/// Visual definitions from the original Rork medals; earning stays in AwardCatalog.
enum MedalShape: String {
    case circle, shield, hexagon, octagon, star, heart, gem, roundedSquare, burst, scallop, pennant, diamond, sun, rosette
    var symbolCenter: CGFloat {
        switch self { case .shield: 0.44; case .gem, .pennant: 0.42; case .star: 0.56; default: 0.5 }
    }
    var symbolScale: CGFloat { self == .star ? 0.24 : self == .gem ? 0.3 : self == .heart ? 0.32 : 0.36 }
}

struct BadgeDesign {
    var shape: MedalShape
    let top: UInt32
    let bottom: UInt32
    let symbol: String
    var text: String? = nil
    var enamel: MedalFace? = nil
    var metal: MedalMetal? = nil
    var ribbons = false
    var face: MedalFace { enamel ?? MedalFace(light: Contrast.mix(top, toward: 0xFFFFFF, amount: 0.35), mid: top, deep: bottom) }

    static func design(for badge: RunBadge) -> BadgeDesign {
        let original = originals[badge.id] ?? BadgeDesign(shape: badge.id.hasPrefix("level-") ? .circle : badge.category == "Heart" ? .heart : .shield,
            top: badge.id.hasPrefix("level-") ? 0xFFB07A : 0xC9D6E3, bottom: badge.id.hasPrefix("level-") ? 0xE0641F : 0x7D8FA3,
            symbol: badge.symbol, text: badge.number)
        return revised(badge, original: original)
    }

    private static let originals: [String: BadgeDesign] = {
        var result: [String: BadgeDesign] = [:]
        func add(_ id: String, _ shape: MedalShape, _ top: UInt32, _ bottom: UInt32, _ symbol: String = "", _ text: String? = nil) {
            result[id] = BadgeDesign(shape: shape, top: top, bottom: bottom, symbol: symbol, text: text)
        }
        add("first", .burst, 0xFF8A3D, 0xD9430C, "shoeprints.fill")
        add("check", .circle, 0x7CC0FF, 0x2A6FD6, "checklist")
        add("measured", .octagon, 0x7584FF, 0x2F3AB8, "gauge.with.needle.fill")
        add("weekend", .pennant, 0xFFB347, 0xE8661A, "sun.max.fill")
        add("single-1", .circle, 0xFFA45C, 0xE0641F, "road.lanes")
        add("single-5K", .circle, 0xFF8A3D, 0xB8460E, "road.lanes", "5K")
        add("single-5mi", .hexagon, 0xFFAA68, 0xD36A21, "", "5mi")
        add("single-10K", .octagon, 0xFF5E7E, 0xB01A45, "", "10K")
        add("single-10", .star, 0xFFB45C, 0xCB6C19, "", "10")
        add("single-½", .shield, 0xC0C9D3, 0x697989, "medal.fill")
        add("single-42K", .burst, 0xFFE27A, 0xC98A00, "crown.fill")
        let miles: [(Int, MedalShape, UInt32, UInt32)] = [
            (5, .circle, 0xC9D6E3, 0x7D8FA3), (10, .circle, 0xA8E0FF, 0x3C95CF),
            (25, .hexagon, 0x8FD18F, 0x3A8A3A), (50, .hexagon, 0xFFC36B, 0xD07A12),
            (100, .shield, 0x9AA3AE, 0x4A525C), (150, .octagon, 0x7FB2FF, 0x2C5BB8),
            (200, .octagon, 0xFF8FB1, 0xC23366), (250, .star, 0x6EE7C8, 0x16967A),
            (300, .star, 0xFFB86B, 0xC9600F), (400, .burst, 0xC79BFF, 0x6B33C9), (500, .burst, 0xFFE27A, 0xC98A00)
        ]
        for (n, shape, top, bottom) in miles {
            add("miles-\(n)", shape, top, bottom, n == 500 ? "crown.fill" : n == 100 ? "mountain.2.fill" : "", "\(n)")
        }
        let runs: [(Int, MedalShape, UInt32, UInt32)] = [
            (5, .circle, 0xB9E3C6, 0x4FA36C), (10, .circle, 0x8FD9A8, 0x2C8A50),
            (25, .hexagon, 0x62C98A, 0x1C6E3D), (50, .octagon, 0x3FB673, 0x0F5A2E),
            (100, .star, 0x2AA862, 0x074424), (200, .burst, 0x1B9152, 0x032E17)
        ]
        for (n, shape, top, bottom) in runs { add("runs-\(n)", shape, top, bottom, n == 200 ? "crown.fill" : "", n == 200 ? nil : "\(n)") }
        add("checks-4", .circle, 0x9AD0FF, 0x3C86CC, "checklist.checked")
        add("checks-12", .hexagon, 0x6FB7FF, 0x1F5FAD, "", "12")
        add("checks-26", .shield, 0x4A9BF0, 0x0E3F7E, "", "26")
        add("checks-52", .burst, 0x4A9BF0, 0x0E3F7E, "", "52")
        add("heart-100", .circle, 0xFF9AA8, 0xD94562, "heart.fill")
        add("heart-500", .hexagon, 0xFF7A8A, 0xBD2A44, "bolt.heart.fill")
        add("heart-1000", .octagon, 0xF55A6F, 0x9E1530, "", "1K")
        add("heart-2500", .shield, 0xE84A64, 0x7E0F23, "", "2.5K")
        add("heart-5000", .star, 0xD93A55, 0x6A0A1B, "", "5K")
        add("heart-10000", .burst, 0xB0213C, 0x3F0510, "crown.fill")
        add("week", .heart, 0xFF9AA8, 0xD94562, "", "150")
        add("hours-10", .roundedSquare, 0x8EC5FF, 0x3A78C9, "hourglass")
        add("hours-24", .circle, 0x6AA8FF, 0x214EA8, "clock.fill")
        add("hours-50", .octagon, 0x5A8CFF, 0x1A2F8A, "", "50h")
        add("hours-100", .shield, 0x3D5BD9, 0x101C5E, "", "100h")
        add("morning", .circle, 0xFFC163, 0xE0700F, "sunrise.fill")
        add("evening", .hexagon, 0x7E6BFF, 0x2A1D8A, "moon.fill")
        add("Winter Runner", .hexagon, 0xBFE6FF, 0x4A9AD6, "snowflake")
        add("Spring Runner", .scallop, 0xB5E88A, 0x58A82C, "camera.macro")
        add("Summer Runner", .burst, 0xFFE066, 0xF59E0B, "sun.max.fill")
        add("Fall Runner", .scallop, 0xF2A65A, 0xA8501A, "leaf.fill")
        add("date-1-1", .burst, 0xFFE27A, 0xC9A000, "party.popper.fill")
        add("date-2-14", .heart, 0xFF8FB0, 0xD61F5C, "heart.fill")
        add("date-2-29", .roundedSquare, 0x9EE6A0, 0x3A9A3E, "hare.fill", "29")
        add("date-3-14", .circle, 0xC8B6FF, 0x6A4FD1, "", "π")
        add("date-3-17", .shield, 0x4FD16B, 0x136B2A, "leaf.fill")
        add("date-4-22", .circle, 0x6FD3FF, 0x1F8A4C, "globe.americas.fill")
        add("date-6-21", .burst, 0xFFF08A, 0xFFA000, "sun.max.fill")
        add("date-7-4", .star, 0x3A5BFF, 0xD62839, "star.fill")
        add("date-9-18", .circle, 0x4A78D9, 0x0F2A6B, "airplane")
        add("date-9-29", .heart, 0x3FB5FF, 0xD61F4A, "globe.americas.fill")
        add("date-10-31", .scallop, 0xFF8A1F, 0x3A1A5E, "theatermasks.fill")
        add("date-11-11", .hexagon, 0x3E73E0, 0x0F2E8A, "star.fill")
        add("date-12-25", .star, 0x3FBF6A, 0xC92A2A, "tree.fill")
        add("date-12-31", .burst, 0xD8C3FF, 0x3B2A7A, "sparkles")
        return result
    }()
}
