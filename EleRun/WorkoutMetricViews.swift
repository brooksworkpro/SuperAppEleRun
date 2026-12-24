import SwiftUI

/// Presentation only. The existing formatter remains authoritative for both units.
struct WorkoutDistanceReading {
    let value: String
    let unit: String
    let alternate: String?
    let full: String
    /// On one line, for the Lock Screen: the same number as the workout screen.
    var text: String { "\(value) \(unit)" }

    init(kilometers: Double?, units: RunUnits) {
        full = units.completedDistance(kilometers)
        let distances = full.components(separatedBy: " (")
        let preferred = distances[0].split(separator: " ", maxSplits: 1)
        value = preferred.first.map(String.init) ?? "—"
        unit = units.distanceSymbol
        alternate = distances.count > 1 ? distances[1].replacingOccurrences(of: ")", with: "") : nil
    }
}
