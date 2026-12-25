import SwiftUI

enum MedalMetal {
    case gold, silver, bronze, platinum
    var stops: [Gradient.Stop] {
        let values: (UInt32, UInt32, UInt32, Double)
        switch self {
        case .gold: values = (0xFFF3C4, 0xF5B627, 0x8A5A05, 0.42)
        case .silver: values = (0xFFFFFF, 0xC9CDD6, 0x5F6675, 0.45)
        case .bronze: values = (0xFFE0C4, 0xCD7F4A, 0x5E2C12, 0.45)
        case .platinum: values = (0xFFFFFF, 0xE6E1D3, 0x857C66, 0.4)
        }
        return [.init(color: Color(hex: values.0), location: 0), .init(color: Color(hex: values.1), location: values.3), .init(color: Color(hex: values.2), location: 1)]
    }
}

struct MedalFace {
    let light: UInt32
    let mid: UInt32
    let deep: UInt32
    var mark: UInt32 = 0xFFFFFF
    var angle: Double? = nil
    var stars = false
    static let ember = Self(light: 0xFFB089, mid: 0xFF6B2C, deep: 0xA8380F)
    static let teal = Self(light: 0xB4FAF2, mid: 0x2BD9C6, deep: 0x0B7A70, mark: 0x05332E)
    static let indigo = Self(light: 0xC6C5FF, mid: 0x5E5CE6, deep: 0x2B2896)
    static let rose = Self(light: 0xFFB3C6, mid: 0xFF375F, deep: 0x9E0F33)
    static let sky = Self(light: 0xCFEFFF, mid: 0x1FA2FF, deep: 0x0A5FB0)
    static let bronze = Self(light: 0xFFD3AE, mid: 0xD98B55, deep: 0x7A3A16, mark: 0x3A1A08)
    static let gold = Self(light: 0xFFF4C2, mid: 0xF5B627, deep: 0x9C6805, mark: 0x4A3203)
    static let night = Self(light: 0x3E4F94, mid: 0x1E2A5A, deep: 0x0A0F2C, mark: 0xFFE08A, stars: true)
    static let sunrise = Self(light: 0xFFE08A, mid: 0xFF8A3D, deep: 0xFF375F, angle: 160)
    static let aurora = Self(light: 0x2BD9C6, mid: 0x5E5CE6, deep: 0xFF375F, angle: 150)
    static func blend(_ a: Self, _ b: Self) -> Self { Self(light: a.mid, mid: Contrast.mix(a.mid, toward: b.mid, amount: 0.5), deep: b.mid, angle: 160) }
}

extension BadgeDesign {
    static func revised(_ badge: RunBadge, original: BadgeDesign) -> BadgeDesign {
        var d = original
        func set(_ shape: MedalShape, _ face: MedalFace, _ rim: MedalMetal = .silver, _ symbol: String? = nil, _ text: String? = nil) {
            d = BadgeDesign(shape: shape, top: face.mid, bottom: face.deep, symbol: symbol ?? original.symbol, text: text, enamel: face, metal: rim)
        }
        switch badge.id {
        case "first": set(.rosette, .ember, .gold, "flag.fill"); d.ribbons = true
        case "check": set(.shield, .teal, .silver, "checkmark")
        case "measured": set(.hexagon, .indigo, .silver, "gauge.with.needle.fill")
        case "week": set(.heart, .rose, .gold, "", "150")
        case "morning": set(.sun, .sunrise, .gold, "sunrise.fill")
        case "weekend": set(.octagon, .sky, .silver, "star.fill")
        case "runs-5": set(.roundedSquare, .bronze, .bronze, "", "5")
        case "level-3":
            // The double chevron came with iOS 18; before that it would show nothing.
            let chevrons = if #available(iOS 18, *) { "chevron.up.2" } else { "chevron.up" }
            set(.diamond, .aurora, .silver, chevrons)
        case "single-1": set(.hexagon, .gold, .platinum, "", badge.number)
        case "evening": set(.circle, .night, .gold, "moon.fill")
        case "back": set(.pennant, .sky, .silver, badge.symbol)
        case "comeback": set(.rosette, .sunrise, .gold, badge.symbol)
        default: break
        }
        if let n = Int(badge.id.replacingOccurrences(of: "level-", with: "")), badge.id.hasPrefix("level-"),
           let i = [5,10,12,15,20,25,30].firstIndex(of: n) {
            let shapes: [MedalShape] = [.octagon,.shield,.hexagon,.star,.sun,.rosette,.burst]
            let faces: [MedalFace] = [.blend(.teal,.sky),.blend(.sky,.indigo),.blend(.indigo,.rose),.blend(.rose,.ember),.blend(.ember,.gold),.aurora,.night]
            set(shapes[i], faces[i], n >= 20 ? .gold : .silver, "", badge.number)
        }
        if badge.id.hasPrefix("runs-"), let n = Int(badge.id.dropFirst(5)), let i = [10,25,50,100,200].firstIndex(of: n) {
            let shapes: [MedalShape] = [.circle,.hexagon,.octagon,.star,.burst]
            let faces: [MedalFace] = [.ember,.rose,.sunrise,.gold,.night]
            set(shapes[i], faces[i], i < 3 ? .gold : i == 3 ? .platinum : .silver, original.symbol, original.text)
        }
        if badge.id.hasPrefix("checks-"), let n = Int(badge.id.dropFirst(7)), let i = [4,12,26,52].firstIndex(of: n) {
            let shapes: [MedalShape] = [.roundedSquare,.hexagon,.shield,.burst]
            let faces: [MedalFace] = [.teal,.sky,.indigo,.aurora]
            set(shapes[i], faces[i], .silver, original.symbol, original.text)
        }
        if badge.id.hasPrefix("hours-"), let n = Int(badge.id.dropFirst(6)), let i = [10,24,50,100].firstIndex(of: n) {
            let shapes: [MedalShape] = [.circle,.roundedSquare,.hexagon,.shield]
            let faces: [MedalFace] = [.sky,.indigo,.night,.aurora]
            set(shapes[i], faces[i], .silver, original.symbol, original.text)
        }
        if badge.id.hasPrefix("miles-"), let n = Int(badge.id.dropFirst(6)), let i = [5,10,25,50,100,150,200,250,300,400,500].firstIndex(of: n) {
            let shapes: [MedalShape] = [.circle,.roundedSquare,.hexagon,.shield,.octagon,.diamond,.star,.sun,.scallop,.rosette,.burst]
            d.shape = shapes[i]
        }
        if d.metal == nil {
            let r = (d.top >> 16) & 255, g = (d.top >> 8) & 255, b = d.top & 255
            d.metal = r > b && r > g ? .gold : .silver
            if r > 220 && g > 180 && b < 150 { d.metal = .platinum }
        }
        if ["single-42K","miles-500","runs-200","checks-52","hours-100","heart-10000","level-30"].contains(badge.id) {
            d.metal = .platinum; d.ribbons = true
        }
        return d
    }
}
