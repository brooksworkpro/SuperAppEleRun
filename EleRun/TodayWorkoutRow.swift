import SwiftUI

/// Today-specific presentation precision; canonical distances and unit conversions stay unchanged.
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
    static func summary(_ workout: WorkoutRecord, units: RunUnits) -> String {
        let pace = workout.pace(units: units).replacingOccurrences(of: " min/", with: " /")
        return "\(distance(workout.completedDistanceKM, units: units)) · \(WorkoutRecord.clock(workout.seconds)) · \(pace)"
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
            TodayRouteThumbnail(workout: workout)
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

private struct TodayRouteThumbnail: View {
    let workout: WorkoutRecord
    private var points: [RoutePoint] {
        (workout.capture?.points ?? []).filter {
            $0.latitude.isFinite && $0.longitude.isFinite && abs($0.latitude) <= 90 && abs($0.longitude) <= 180
        }
    }
    private var symbol: String {
        WorkoutKind.displayName(workout.title) == WorkoutKind.walk.rawValue ? "figure.walk" : "figure.run"
    }
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: Radius.control, style: .continuous).fill(RunStyle.canvas(.dark))
            if points.count > 1 {
                Canvas { context, size in
                    context.stroke(route(in: size), with: .color(RunStyle.orange),
                                   style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                }.padding(Space.x12)
            } else {
                Image(systemName: symbol).font(RunType.title).foregroundStyle(RunStyle.orange)
            }
        }.frame(width: 64, height: 64).accessibilityHidden(true)
    }

    private func route(in size: CGSize) -> Path {
        let points = points
        guard let first = points.first else { return Path() }
        let latitudeScale = max(0.01, cos(first.latitude * .pi / 180))
        let positions = points.map { point -> CGPoint in
            var longitude = point.longitude - first.longitude
            if longitude > 180 { longitude -= 360 }
            if longitude < -180 { longitude += 360 }
            return CGPoint(x: longitude * latitudeScale, y: -point.latitude)
        }
        let minX = positions.map(\.x).min() ?? 0, maxX = positions.map(\.x).max() ?? 0
        let minY = positions.map(\.y).min() ?? 0, maxY = positions.map(\.y).max() ?? 0
        let scale = min(size.width / max(0.00001, maxX - minX), size.height / max(0.00001, maxY - minY))
        var path = Path()
        for (index, position) in positions.enumerated() {
            let projected = CGPoint(x: (position.x - (minX + maxX) / 2) * scale + size.width / 2,
                                    y: (position.y - (minY + maxY) / 2) * scale + size.height / 2)
            if index == 0 || points[index].segment != points[index - 1].segment { path.move(to: projected) }
            else { path.addLine(to: projected) }
        }
        return path
    }
}
