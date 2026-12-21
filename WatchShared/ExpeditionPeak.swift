import Foundation

/// Published summit elevations, rounded to metres (sources in the design notes).
/// One lifetime total advances every landmark. Never spend metres at a summit.
enum ExpeditionPeak: Int, CaseIterable, Identifiable, Sendable {
    case primrose = 63, arthur = 251, scafell = 978, wyddfa = 1085
    case nevis = 1345, fuji = 3776, kilimanjaro = 5895, everest = 8849

    var id: Int { rawValue }
    var meters: Double { Double(rawValue) }
    var name: String {
        switch self {
        case .primrose: "Primrose Hill"
        case .arthur: "Arthur’s Seat"
        case .scafell: "Scafell Pike"
        case .wyddfa: "Yr Wyddfa"
        case .nevis: "Ben Nevis"
        case .fuji: "Mount Fuji"
        case .kilimanjaro: "Kilimanjaro"
        case .everest: "Mount Everest"
        }
    }
    var location: String {
        switch self {
        case .primrose: "London, England"
        case .arthur: "Edinburgh, Scotland"
        case .scafell: "Lake District, England"
        case .wyddfa: "Eryri, Wales"
        case .nevis: "Highlands, Scotland"
        case .fuji: "Honshu, Japan"
        case .kilimanjaro: "Tanzania"
        case .everest: "Himalayas, Nepal & China"
        }
    }
    var position: Int { (Self.allCases.firstIndex(of: self) ?? 0) + 1 }
    static func format(_ meters: Double, imperial: Bool) -> String {
        let value = imperial ? meters / 0.3048 : meters
        let unit = imperial ? "ft" : "m"
        if value > 0 && value < 1 { return "<1 \(unit)" }
        return "\(value.rounded().formatted(.number.precision(.fractionLength(0)))) \(unit)"
    }
}
