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
            if capture.distanceMeters > 0 {
                LabeledContent("GPS estimate", value: store.preferences.units.distance(capture.distanceMeters / 1000))
            }
            if capture.ascentMeters > 0 {
                LabeledContent("Estimated ascent", value: store.preferences.units.elevation(capture.ascentMeters))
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
            ForEach(capture.splits) { split in
                LabeledContent("Kilometer \(split.id)", value: WorkoutRecord.clock(split.seconds))
            }
            if !capture.splits.isEmpty { Text("Recorded GPS kilometer splits, excluding pauses. Edited distance does not recalculate these splits.").font(.caption).foregroundStyle(.secondary) }
        }
    }
}
