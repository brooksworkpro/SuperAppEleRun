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

/// Art direction around the existing 05:00 and 21:00 skies. Uses wall time
/// only, with no location, weather, or claim to predict local sunrise.
struct ClimbTwilight: Equatable {
    let nightFraction: Double
    let warmth: Double
    let isDawn: Bool

    init(at date: Date, calendar: Calendar = .current) {
        let clock = calendar.dateComponents([.hour, .minute], from: date)
        let hour = Double(clock.hour ?? 12) + Double(clock.minute ?? 0) / 60
        isDawn = hour < 12
        let offset = isDawn ? 5 - hour : hour - 21
        let x = min(1, max(0, (offset + 1) / 2))
        nightFraction = x * x * (3 - 2 * x)
        warmth = 4 * nightFraction * (1 - nightFraction)
    }

    /// Reuse Today's visible clock. Outside the two transition windows the
    /// next regular sky change may come first. No per-frame calendar work.
    static func nextUpdate(after date: Date, calendar: Calendar = .current) -> Date {
        let hour = calendar.component(.hour, from: date)
        if (4..<6).contains(hour) || (20..<22).contains(hour) {
            return date.addingTimeInterval(300)
        }
        let start = hour < 4 || hour >= 22 ? 4 : 20
        return calendar.nextDate(after: date, matching: DateComponents(hour: start, minute: 0, second: 0),
                                 matchingPolicy: .nextTime) ?? date.addingTimeInterval(3600)
    }

    /// Brighter stars appear before the fainter points. An animated entrance
    /// is brief and staggered. A still frame always shows the settled state.
    static func visibility(darkness: Double, brightness: Double, seconds: Double?) -> Double {
        let threshold = (1 - brightness) * 0.68
        let light = min(1, max(0, (darkness - threshold) / 0.32))
        guard let seconds else { return light }
        let opening = min(1, max(0, (seconds - threshold * 6) / 2))
        return light * (0.25 + 0.75 * opening)
    }
}
