import MapKit
import SwiftUI

struct WorkoutRouteView: View {
    let capture: WorkoutCapture
    var interactive = false
    private struct Segment: Identifiable {
        var id: UUID
        var jog: Bool
        var routeSegment: Int
        var coordinates: [CLLocationCoordinate2D]
    }
    private var segments: [Segment] {
        var result: [Segment] = []
        for point in capture.points {
            let jog = point.phase == "Easy jog"
            if result.last?.routeSegment == point.segment, result.last?.jog == jog {
                result[result.count - 1].coordinates.append(point.coordinate)
            } else {
                // Never join a pause or a low-quality GPS gap with an invented route line.
                result.append(Segment(id: point.id, jog: jog, routeSegment: point.segment, coordinates: [point.coordinate]))
            }
        }
        return result
    }
    var body: some View {
        Map(initialPosition: .automatic, interactionModes: interactive ? .all : []) {
            ForEach(segments) { segment in
                if segment.coordinates.count > 1 {
                    MapPolyline(coordinates: segment.coordinates)
                        .stroke(segment.jog ? RunStyle.orange : RunStyle.blue, lineWidth: 5)
                }
            }
            if let first = capture.points.first { Marker("Start", systemImage: "flag", coordinate: first.coordinate).tint(.green) }
            if let last = capture.points.last { Marker("Finish", systemImage: "flag.checkered", coordinate: last.coordinate).tint(RunStyle.orange) }
        }.mapStyle(.standard(pointsOfInterest: .excludingAll))
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .accessibilityLabel("Recorded GPS route. Orange indicates jog phases, blue indicates walking; gaps are not connected.")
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
                    WorkoutRouteView(capture: capture, interactive: true).ignoresSafeArea(edges: .bottom).navigationTitle("Your route")
                }
                Text("Orange: jog phases · Blue: walking. Colors describe the plan, not measured intensity.").font(.caption).foregroundStyle(.secondary)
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
