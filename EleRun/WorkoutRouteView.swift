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
                    .stroke(segment.band.color, style: StrokeStyle(lineWidth: 5, lineCap: .round,
                        dash: segment.jog ? [] : [6, 5]))
            }
            if let first = capture.points.first { Marker("Start", systemImage: "flag", coordinate: first.coordinate).tint(.green) }
            if let last = capture.points.last { Marker("Finish", systemImage: "flag.checkered", coordinate: last.coordinate).tint(RunStyle.orange) }
        }.mapStyle(.standard(pointsOfInterest: .excludingAll))
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .accessibilityLabel("Recorded GPS route. Blue is slower, green usual, orange faster than your typical speed in this workout. Dashed lines are walks, solid lines jogs. Gray is unclassified; gaps are not connected.")
    }
}

struct WorkoutCaptureSection: View {
    @Environment(EleRunStore.self) private var store
    let capture: WorkoutCapture
    var body: some View {
        Section(capture.mode == .outdoor ? "Recorded outdoors" : "Recorded indoors") {
            if capture.points.count > 1 {
                WorkoutRouteView(capture: capture).frame(height: 210)
                NavigationLink("Explore route") {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 18) {
                            WorkoutRouteView(capture: capture, interactive: true).frame(height: 420)
                            RouteSpeedLegend(hasSpeedComparison: RouteSpeedAnalysis(points: capture.points).hasSpeedComparison)
                        }.padding()
                    }.navigationTitle("Your route")
                }
                RouteSpeedLegend(hasSpeedComparison: RouteSpeedAnalysis(points: capture.points).hasSpeedComparison)
            } else if capture.mode == .outdoor {
                Text("No usable route was recorded. Location access or GPS quality may have limited this workout; enter a known distance or leave it blank.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            if let kilometers = capture.recordedDistanceKM {
                LabeledContent("GPS estimate", value: store.preferences.units.completedDistance(kilometers))
                    .accessibilityIdentifier("workout.gpsDistance")
            }
            let elevation = WorkoutElevation(capture: capture)
            if let ascent = elevation.ascent {
                LabeledContent("Estimated ascent", value: store.preferences.units.elevation(ascent))
            }
            if let descent = elevation.descent {
                LabeledContent("Estimated descent", value: store.preferences.units.elevation(descent))
            }
            if let average = capture.averageHR {
                LabeledContent("Mean sampled heart rate", value: "\(Int(average.rounded())) bpm")
                Text("From available shared Health samples during the workout. Coverage may be incomplete; this is not continuous sensor monitoring.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if capture.gaps > 0 {
                Text("\(capture.gaps) GPS-quality gaps. Distance and elevation may be incomplete. You can correct the reviewed distance without changing the original route.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            splitRows
        }
    }
    @ViewBuilder private var splitRows: some View {
        let units = store.preferences.units
        if units == .imperial, capture.points.count < 2, !capture.splits.isEmpty {
            ForEach(capture.splits) { split in
                LabeledContent("GPS checkpoint · \(units.distance(Double(split.id)))",
                    value: WorkoutRecord.clock(capture.splits.filter { $0.id <= split.id }.reduce(0) { $0 + $1.seconds }))
            }
            Text("This older workout saved checkpoints without route points. Times are cumulative; full-mile split times are unavailable.")
                .font(.caption).foregroundStyle(.secondary)
        } else {
            let splits = capture.displaySplits(units: units)
            ForEach(splits) { split in
                LabeledContent("\(units.splitName) \(split.id)", value: WorkoutRecord.clock(split.seconds))
            }
            if !splits.isEmpty {
                Text("GPS \(units == .imperial ? "mile" : "kilometer") splits, excluding pauses. Boundary times are interpolated from recorded fixes. Edited distance does not recalculate these splits.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}
