import SwiftUI
import UIKit

struct ActiveWorkoutPanel: View {
    @Environment(EleRunStore.self) private var journal
    @Environment(\.openURL) private var openURL
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    let session: ActiveSession
    @ScaledMetric(relativeTo: .largeTitle) private var timerSize = 68.0
    private var runtime: WorkoutRuntime { journal.runtime }
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { timeline in panel(at: timeline.date) }
    }
    private func panel(at date: Date) -> some View {
        let elapsed = session.elapsed(at: date)
        let phase = session.phase(at: date)
        let completed = elapsed >= session.totalSeconds
        return VStack(spacing: 16) {
            HStack {
                Label(session.autoPaused == true ? "AUTO-PAUSED" : session.isPaused ? "PAUSED" : "RECORDING", systemImage: session.isPaused ? "pause.circle" : "circle.fill")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(session.isPaused ? RunStyle.orange : Color.secondary)
                Spacer()
                Text(session.options?.mode == .outdoor ? "OUTDOOR" : "INDOOR").font(.caption).foregroundStyle(.secondary)
            }
            clock(elapsed: elapsed, phase: phase, completed: completed)
            WorkoutCoachControls()
            metrics(at: date)
            Text(completed ? "Workout complete. Finish and save." : phase.0.cue)
                .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            if session.options?.mode == .outdoor, let capture = runtime.capture, capture.points.count > 1 {
                WorkoutRouteView(capture: capture)
                    .containerRelativeFrame(.vertical) { height, _ in min(170, max(110, height * 0.26)) }
                    .overlay(RoundedRectangle(cornerRadius: RunStyle.cornerRadius)
                        .strokeBorder(RunStyle.hairline(scheme), lineWidth: 1))
            }
            status
        }
    }
    private func clock(elapsed: Double, phase: (WorkoutPhase, Double), completed: Bool) -> some View {
        let remaining = WorkoutRecord.clock(ceil(max(0, phase.0.seconds - phase.1)))
        return ZStack {
            Circle().stroke(RunStyle.raised(scheme), lineWidth: 12)
            Circle().trim(from: 0, to: elapsed / max(1, session.totalSeconds))
                .stroke(RunStyle.orange.gradient, style: StrokeStyle(lineWidth: 12, lineCap: .round)).rotationEffect(.degrees(-90))
            VStack(spacing: 12) {
                Text(completed ? "Done." : phase.0.title)
                    .font(.title3.weight(.semibold)).foregroundStyle(.primary)
                Text(remaining)
                    .font(.system(size: timerSize, weight: .semibold)).tracking(-2).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .accessibilityLabel("Time remaining in this phase").accessibilityValue(remaining)
                Text("\(WorkoutRecord.clock(elapsed)) total elapsed")
                    .font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
            }.padding(30)
        }.frame(maxWidth: typeSize.isAccessibilitySize ? 340 : 300)
            .aspectRatio(1, contentMode: .fit).padding(.vertical, 4)
    }
    private func metrics(at date: Date) -> some View {
        let units = journal.preferences.units
        let outdoor = session.options?.mode == .outdoor
        let reading = WorkoutDistanceReading(kilometers: outdoor ? runtime.distanceMeters / 1000 : nil, units: units)
        let columns = Array(repeating: GridItem(.flexible(), spacing: 16), count: typeSize.isAccessibilitySize ? 1 : 2)
        return LazyVGrid(columns: columns, alignment: .leading, spacing: 16) {
            MetricTile(title: outdoor ? "GPS distance" : "Distance · add after", value: reading.value, unit: reading.unit, prominent: true)
            MetricTile(title: "Current GPS pace", reading: currentPace, prominent: true)
            MetricTile(title: "Recent Health heart rate", value: recentHeartRate(at: date), unit: "bpm", prominent: true)
            if outdoor, let capture = runtime.capture, let ascent = WorkoutElevation(capture: capture).ascent {
                MetricTile(title: "Elevation gain", reading: units.elevation(ascent), prominent: true)
            } else {
                MetricTile(title: "Workout remaining", value: WorkoutRecord.clock(max(0, session.totalSeconds - session.elapsed(at: date))), unit: "min:sec", prominent: true)
            }
        }.runCard()
    }
    private var currentPace: String {
        guard let speed = runtime.currentSpeed, speed >= 0.3, !session.isPaused else { return "—" }
        return journal.preferences.units.pace(seconds: 1000 / speed, kilometers: 1)
    }
    private func recentHeartRate(at date: Date) -> String {
        guard let hr = runtime.currentHR, date.timeIntervalSince(hr.date) >= 0,
              date.timeIntervalSince(hr.date) <= 60 else { return "—" }
        return "\(Int(hr.bpm))"
    }
    private var status: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let status = runtime.status {
                Text(status).font(.caption.weight(.medium)).foregroundStyle(RunStyle.orange)
            }
            if session.options?.mode == .outdoor {
                Label(session.isPaused ? "GPS distance paused" : runtime.gps.status(units: journal.preferences.units), systemImage: "location")
                if runtime.gps.denied {
                    Button("Open iPhone Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                }
            }
            if session.options?.mode == .outdoor, session.options?.autoPause == true { Text(runtime.motion.status) }
            if let message = runtime.activityMessage { Text(message) }
            Text("GPS distance and ascent are estimates.")
        }.font(.caption2).foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 8)
    }
}
