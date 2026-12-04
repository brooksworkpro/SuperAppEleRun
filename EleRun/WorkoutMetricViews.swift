import SwiftUI

/// Presentation only. The existing formatter remains authoritative for both units.
struct WorkoutDistanceReading {
    let value: String
    let unit: String
    let alternate: String?
    let full: String

    init(kilometers: Double?, units: RunUnits) {
        full = units.completedDistance(kilometers)
        let distances = full.components(separatedBy: " (")
        let preferred = distances[0].split(separator: " ", maxSplits: 1)
        value = preferred.first.map(String.init) ?? "—"
        unit = units.distanceSymbol
        alternate = distances.count > 1 ? distances[1].replacingOccurrences(of: ")", with: "") : nil
    }
}

struct WorkoutDistanceHero: View {
    let workout: WorkoutRecord
    let units: RunUnits
    @ScaledMetric(relativeTo: .largeTitle) private var numberSize = 80.0

    var body: some View {
        let reading = WorkoutDistanceReading(kilometers: workout.completedDistanceKM, units: units)
        VStack(alignment: .leading, spacing: 8) {
            Text(workout.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute()))
                .font(.subheadline).foregroundStyle(.secondary)
            Text(workout.title).font(.title2.bold()).padding(.bottom, 8)
            Text(reading.value).font(.system(size: numberSize, weight: .light))
                .tracking(-3).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
            Text(reading.unit).font(.title3.weight(.medium)).foregroundStyle(.secondary)
            HStack(spacing: 8) {
                Text("Total distance")
                if let alternate = reading.alternate { Text("· \(alternate)") }
            }.font(.caption).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 12)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("workout.distanceHero")
    }
}

struct WorkoutSummaryGrid: View {
    let workout: WorkoutRecord
    let units: RunUnits
    @Environment(\.dynamicTypeSize) private var typeSize
    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 16), count: typeSize.isAccessibilitySize ? 1 : 3)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            LazyVGrid(columns: columns, alignment: .leading, spacing: 16) {
                MetricTile(title: "Active time", value: WorkoutRecord.clock(workout.seconds), unit: "min:sec", compact: true)
                MetricTile(title: "Avg pace", reading: workout.pace(units: units), compact: true)
                MetricTile(title: "Avg heart rate", value: workout.capture?.averageHR.map { "\(Int($0.rounded()))" } ?? "—", unit: "bpm", compact: true)
            }
            Divider()
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: typeSize.isAccessibilitySize ? 1 : 2), alignment: .leading, spacing: 16) {
                if let capture = workout.capture, capture.mode == .outdoor {
                    let elevation = WorkoutElevation(capture: capture)
                    MetricTile(title: "Elevation gain", reading: elevation.ascent.map { units.elevation($0) } ?? "—")
                        .accessibilityIdentifier("workout.elevationGain")
                    MetricTile(title: "Elevation loss", reading: elevation.descent.map { units.elevation($0) } ?? "—")
                        .accessibilityIdentifier("workout.elevationLoss")
                }
                if let terrain = workout.terrainEffortKM {
                    MetricTile(title: "Hill effort", reading: units.terrainEffort(terrain))
                        .accessibilityIdentifier("workout.terrainEffort")
                }
                MetricTile(title: "Activity minutes", value: "\(Int(workout.heartMinutes))", unit: "min")
            }
        }.padding(.vertical, 8)
    }
}
