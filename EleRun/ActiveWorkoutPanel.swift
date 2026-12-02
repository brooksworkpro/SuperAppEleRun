import SwiftUI
import UIKit

struct ActiveWorkoutPanel: View {
    @Environment(EleRunStore.self) private var journal
    @Environment(\.openURL) private var openURL
    let session: ActiveSession
    private var runtime: WorkoutRuntime { journal.runtime }
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { timeline in panel(at: timeline.date) }
    }
    private func panel(at date: Date) -> some View {
        let elapsed = session.elapsed(at: date)
        let phase = session.phase(at: date)
        let completed = elapsed >= session.totalSeconds
        return VStack(spacing: 24) {
            HStack {
                Label(session.autoPaused == true ? "AUTO-PAUSED" : session.isPaused ? "PAUSED" : "RECORDING", systemImage: session.isPaused ? "pause.circle" : "circle.fill")
                    .font(.caption.monospaced()).foregroundStyle(RunStyle.orange)
                Spacer()
                Text(session.options?.mode == .outdoor ? "OUTDOOR" : "INDOOR").font(.caption).foregroundStyle(.secondary)
            }
            clock(elapsed: elapsed, phase: phase, completed: completed)
            Text(completed ? "Take a moment to notice what you accomplished. Finish and save when you're ready." : phase.0.cue)
                .font(.title3.weight(.medium)).multilineTextAlignment(.center).frame(minHeight: 70)
            metrics(at: date)
            status
        }
    }
    private func clock(elapsed: Double, phase: (WorkoutPhase, Double), completed: Bool) -> some View {
        let remaining = WorkoutRecord.clock(ceil(max(0, phase.0.seconds - phase.1)))
        return ZStack {
            Circle().stroke(.primary.opacity(0.07), lineWidth: 10)
            Circle().trim(from: 0, to: elapsed / max(1, session.totalSeconds))
                .stroke(RunStyle.orange, style: StrokeStyle(lineWidth: 10, lineCap: .round)).rotationEffect(.degrees(-90))
            VStack(spacing: 9) {
                Text(completed ? "You showed up." : phase.0.title).font(.title2.bold())
                Text(remaining)
                    .font(.system(size: 55, weight: .light)).monospacedDigit()
                    .accessibilityLabel("Time remaining in this phase")
                    .accessibilityValue(remaining)
                Text("\(WorkoutRecord.clock(elapsed)) total elapsed")
                    .font(.caption).monospacedDigit().foregroundStyle(.secondary)
            }
        }.frame(maxWidth: 290).aspectRatio(1, contentMode: .fit).padding(12)
    }
    private func metrics(at date: Date) -> some View {
        VStack(spacing: 18) {
            HStack {
                MetricTile(title: "Goal", value: "\(Int(session.totalSeconds / 60))", unit: "minutes")
                MetricTile(title: "Distance", value: session.options?.mode == .outdoor ? journal.preferences.units.distance(runtime.distanceMeters / 1000) : "Manual", unit: session.options?.mode == .outdoor ? "GPS estimate" : "add when finished")
            }
            if let speed = runtime.currentSpeed, speed >= 0.3, !session.isPaused {
                LabeledContent("Current GPS pace", value: pace(speed)).font(.subheadline.monospacedDigit())
            }
            if let hr = runtime.currentHR, date.timeIntervalSince(hr.date) >= 0, date.timeIntervalSince(hr.date) <= 60 {
                LabeledContent("Recent Health heart rate", value: "\(Int(hr.bpm)) bpm").font(.subheadline.monospacedDigit())
                Text("A shared sample, not an iPhone heart-rate sensor. No heart-rate target is prescribed.").font(.caption).foregroundStyle(.secondary)
            }
        }.runCard()
    }
    private var status: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let status = runtime.status { Text(status).foregroundStyle(RunStyle.orange) }
            if session.options?.mode == .outdoor {
                Label(session.isPaused ? "GPS distance paused" : runtime.gps.status(units: journal.preferences.units), systemImage: "location")
                if runtime.gps.denied {
                    Button("Open iPhone Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                }
            }
            if session.options?.autoPause == true { Text(runtime.motion.status) }
            if let message = runtime.activityMessage { Text(message) }
            Text("GPS distance and ascent are estimates. Route gaps are not filled in, and intensity stays self-reported.")
        }.font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
    }
    private func pace(_ speed: Double) -> String {
        journal.preferences.units.pace(seconds: 1000 / speed, kilometers: 1)
    }
}
