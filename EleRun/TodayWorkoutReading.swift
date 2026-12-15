import Foundation

/// Presentation precision only; canonical distances and unit conversions stay unchanged.
enum TodayWorkoutReading {
    static func distance(_ kilometers: Double?, units: RunUnits, precision: Int = 2) -> String {
        guard let kilometers, kilometers.isFinite, kilometers >= 0 else { return "—" }
        let value = units.distanceValue(kilometers)
        let threshold = pow(10, -Double(precision))
        let number = value > 0 && value < threshold
            ? "<" + threshold.formatted(.number.precision(.fractionLength(precision)))
            : value.formatted(.number.precision(.fractionLength(precision)))
        return "\(number) \(units.distanceSymbol)"
    }
    static func pace(_ workout: WorkoutRecord, units: RunUnits) -> String {
        workout.pace(units: units).replacingOccurrences(of: " min/", with: " /")
    }
}
