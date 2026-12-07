import SwiftUI

struct WorkoutSummaryStats: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let workout: WorkoutRecord
    let units: RunUnits
    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 16), count: typeSize.isAccessibilitySize ? 1 : 2)
    }
    var body: some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: 24) {
            MetricTile(title: "Distance", value: distance, unit: workout.completedDistanceKM == nil ? "" : units.distanceSymbol)
                .accessibilityIdentifier("workout.completedDistance")
            MetricTile(title: "Active time", value: WorkoutRecord.clock(workout.seconds), unit: "min:sec")
            MetricTile(title: "Avg pace", reading: workout.pace(units: units))
            if let capture = workout.capture, capture.mode == .outdoor {
                MetricTile(title: "Elevation gain", reading: WorkoutElevation(capture: capture, forDisplay: true).ascent.map { units.elevation($0) } ?? "—")
                    .accessibilityIdentifier("workout.elevationGain")
            } else {
                MetricTile(title: "Activity minutes", value: "\(Int(workout.heartMinutes))", unit: "min")
            }
        }.emberCard()
    }
    private var distance: String {
        guard let km = workout.completedDistanceKM else { return "—" }
        return units.distanceValue(km).formatted(.number.precision(.fractionLength(2)))
    }
}

struct WorkoutSummaryDetails: View {
    let workout: WorkoutRecord
    let units: RunUnits
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Details").font(RunType.headline)
            WorkoutClockTimes(workout: workout)
            if let capture = workout.capture { captureDetails(capture) }
            if !workout.note.isEmpty {
                Divider()
                Text(workout.note).font(RunType.body)
            }
        }.font(RunType.subheadline).emberCard()
    }

    @ViewBuilder private func captureDetails(_ capture: WorkoutCapture) -> some View {
        if let kilometers = capture.recordedDistanceKM {
            LabeledContent("GPS distance", value: units.completedDistance(kilometers))
                .accessibilityIdentifier("workout.gpsDistance")
        }
        if capture.mode == .outdoor {
            LabeledContent("Elevation loss", value: WorkoutElevation(capture: capture, forDisplay: true).descent.map { units.elevation($0) } ?? "—")
                .accessibilityIdentifier("workout.elevationLoss")
        }
        if let terrain = workout.terrainEffortKM {
            LabeledContent("Hill effort", value: units.terrainEffort(terrain))
                .accessibilityIdentifier("workout.terrainEffort")
        }
        if let average = capture.averageHR {
            LabeledContent("Mean sampled heart rate", value: "\(Int(average.rounded())) bpm")
            Text("Available Health samples only. Coverage may be incomplete.")
                .font(RunType.caption).foregroundStyle(.secondary)
        }
        if capture.gaps > 0 {
            Text("\(capture.gaps) GPS gaps. Distance and elevation may be incomplete.")
                .font(RunType.caption).foregroundStyle(.secondary)
        }
    }
}

struct WorkoutActivityFact: View {
    @Environment(EleRunStore.self) private var store
    let workout: WorkoutRecord
    var body: some View {
        let fact = HealthFacts.fact(id: workout.id, minutes: workout.seconds / 60, age: store.profile.currentAge(at: .now))
        VStack(alignment: .leading, spacing: 12) {
            Text("Activity facts").font(RunType.headline)
            Label(fact.title, systemImage: "sparkles").font(RunType.headline).foregroundStyle(RunStyle.accentText)
            Text(fact.body).font(RunType.subheadline)
            Link(destination: fact.url) { Text("\(fact.source) ↗").minimumTapTarget() }.font(RunType.caption)
        }.emberCard()
    }
}
