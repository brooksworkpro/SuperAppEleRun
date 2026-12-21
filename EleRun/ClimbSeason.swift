import Foundation

/// A calendar palette, never weather or a guess at the runner's location.
enum ClimbSeason: CaseIterable {
    case winter, spring, summer, autumn

    static func at(_ date: Date = .now, timeZone: TimeZone = .current) -> Self {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        switch cal.component(.month, from: date) {
        case 3...5: return .spring
        case 6...8: return .summer
        case 9...11: return .autumn
        default: return .winter
        }
    }
}
