import MapKit
import SwiftUI

struct WorkoutRouteView: View {
    let capture: WorkoutCapture
    var interactive = false
    private var analysis: RouteSpeedAnalysis { RouteSpeedAnalysis(points: capture.points) }
    var body: some View {
        Map(initialPosition: .automatic, interactionModes: interactive ? .all : []) {
            ForEach(analysis.segments) { segment in
                MapPolyline(coordinates: segment.coordinates)
                    .stroke(segment.band.color, style: StrokeStyle(lineWidth: 4, lineCap: .round,
                        dash: segment.jog ? [] : [6, 5]))
            }
            if let first = capture.points.first { Marker("Start", systemImage: "flag", coordinate: first.coordinate).tint(.green) }
            if let last = capture.points.last { Marker("Finish", systemImage: "flag.checkered", coordinate: last.coordinate).tint(RunStyle.orange) }
        }.mapStyle(.standard(pointsOfInterest: .excludingAll))
            .clipShape(RoundedRectangle(cornerRadius: RunStyle.cornerRadius))
            .accessibilityLabel("GPS route. Blue: slower; green: usual; orange: faster within this workout. Dashed: walks; solid: jogs; gray: unknown. Gaps stay unconnected.")
    }
}

struct WorkoutCaptureSection: View {
    @Environment(EleRunStore.self) private var store
    let capture: WorkoutCapture
    var body: some View {
        Group {
            WorkoutElevationChart(capture: capture, units: store.preferences.units)
            splitSection
            if capture.points.count > 1 { routeSection }
            recordedDetails
        }
    }
    private var routeSection: some View {
        Section("Route") {
            WorkoutRouteView(capture: capture).frame(height: 300).padding(.vertical, 8)
            NavigationLink("Explore route") {
                ScrollView {
                    VStack(alignment: .leading, spacing: RunStyle.sectionSpacing) {
                        WorkoutRouteView(capture: capture, interactive: true).frame(height: 420)
                        RouteSpeedLegend(hasSpeedComparison: RouteSpeedAnalysis(points: capture.points).hasSpeedComparison)
                    }.padding()
                }.navigationTitle("Your route")
            }
            RouteSpeedLegend(hasSpeedComparison: RouteSpeedAnalysis(points: capture.points).hasSpeedComparison)
        }
    }
    private var recordedDetails: some View {
        Section(capture.mode == .outdoor ? "Recorded outdoors" : "Recorded indoors") {
            if capture.points.count < 2, capture.mode == .outdoor {
                Text("No route recorded. Enter a known distance or leave blank.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            if let kilometers = capture.recordedDistanceKM {
                LabeledContent("GPS estimate", value: store.preferences.units.completedDistance(kilometers))
                    .accessibilityIdentifier("workout.gpsDistance")
            }
            WorkoutElevationMetrics(capture: capture, units: store.preferences.units)
            if let terrain = capture.terrainEffortKM {
                LabeledContent("Terrain effort", value: store.preferences.units.terrainEffort(terrain))
                    .accessibilityIdentifier("workout.terrainEffort")
            }
            if let average = capture.averageHR {
                LabeledContent("Mean sampled heart rate", value: "\(Int(average.rounded())) bpm")
                Text("Available Health samples only. Coverage may be incomplete.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if capture.gaps > 0 {
                Text("\(capture.gaps) GPS gaps. Distance and elevation may be incomplete.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }.monospacedDigit()
    }
    @ViewBuilder private var splitSection: some View {
        let units = store.preferences.units
        if units == .imperial, capture.points.count < 2, !capture.splits.isEmpty {
            Section("GPS checkpoints") {
                ForEach(capture.splits) { split in
                    splitRow("\(units.distance(Double(split.id)))",
                             time: WorkoutRecord.clock(capture.splits.filter { $0.id <= split.id }.reduce(0) { $0 + $1.seconds }))
                }
                Text("Cumulative checkpoint times only. Mile splits aren’t available.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        } else {
            let splits = capture.displaySplits(units: units)
            if !splits.isEmpty {
                Section("Splits") {
                    HStack {
                        Text(units.splitName)
                        Spacer()
                        Text("Time")
                    }.font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    ForEach(splits) { split in
                        splitRow("\(split.id)", time: WorkoutRecord.clock(split.seconds))
                    }
                    Text("GPS \(units == .imperial ? "mile" : "kilometer") splits exclude pauses. Distance edits don’t change split times.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }
    private func splitRow(_ title: String, time: String) -> some View {
        HStack(spacing: 20) {
            Text(title).font(.body.weight(.semibold)).monospacedDigit()
                .foregroundStyle(.secondary).frame(minWidth: 36, alignment: .leading)
            Spacer(minLength: 8)
            Text(time).font(.title2.weight(.semibold)).monospacedDigit()
                .multilineTextAlignment(.trailing)
        }.frame(minHeight: 52).padding(.vertical, 4)
            .accessibilityElement(children: .combine)
    }
}
