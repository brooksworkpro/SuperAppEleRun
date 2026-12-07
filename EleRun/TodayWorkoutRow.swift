import SwiftUI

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
    static func summary(_ workout: WorkoutRecord, units: RunUnits) -> String {
        "\(distance(workout.completedDistanceKM, units: units)) · \(WorkoutRecord.clock(workout.seconds)) · \(pace(workout, units: units))"
    }
}

struct TodayWorkoutRow: View {
    let workout: WorkoutRecord
    let units: RunUnits
    @Environment(\.dynamicTypeSize) private var typeSize
    private var day: String {
        if Calendar.current.isDateInToday(workout.date) { return "Today" }
        if Calendar.current.isDateInYesterday(workout.date) { return "Yesterday" }
        return workout.date.formatted(date: .abbreviated, time: .omitted)
    }
    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.x12))
            : AnyLayout(HStackLayout(spacing: Space.x12))
        layout {
            TodayRouteThumbnail(workout: workout, size: 64)
            VStack(alignment: .leading, spacing: Space.x4) {
                Text("Last workout · \(day)").font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
                Text(WorkoutKind.displayName(workout.title)).font(RunType.headline).foregroundStyle(RunStyle.primaryText)
                Text(TodayWorkoutReading.summary(workout, units: units))
                    .font(RunType.subheadline).foregroundStyle(RunStyle.secondaryText)
            }.frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right").font(RunType.caption).foregroundStyle(RunStyle.tertiaryText)
                .accessibilityHidden(true)
        }.emberCard().accessibilityElement(children: .combine)
    }
}
