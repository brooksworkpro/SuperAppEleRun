import SwiftUI
import UIKit

struct ActiveWorkoutPanel: View {
    @Environment(EleRunStore.self) private var journal
    @Environment(\.openURL) private var openURL
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    let session: ActiveSession
    let date: Date
    private var runtime: WorkoutRuntime { journal.runtime }

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 0) {
                    WorkoutSessionBar(session: session, date: date)
                    status.padding(.top, Space.x12)
                    Spacer(minLength: Space.x8)
                    WorkoutPhaseHero(session: session, date: date)
                    Spacer(minLength: Space.x8)
                    metrics
                    coachLine.padding(.top, Space.x16)
                    effortTarget
                }
                .frame(minHeight: max(0, geometry.size.height - 40))
                .padding(20)
            }.scrollBounceBehavior(.basedOnSize)
        }
    }

    private var status: some View {
        VStack(alignment: .leading, spacing: Space.x8) {
            if journal.safetyHold {
                Text("Warning symptoms are recorded. Hold off on resuming and seek medical advice.")
                    .foregroundStyle(RunStyle.accentText)
            }
            if let status = runtime.status { Text(status).foregroundStyle(RunStyle.accentText) }
            if let note = WatchWorkoutLink.shared.status { Text(note) }
            if session.isPaused, session.elapsed(at: date) < session.totalSeconds {
                Text(session.autoPaused == true ? "Auto-paused" : "Paused")
            }
            if session.options?.mode == .outdoor, !runtime.gps.hasFix {
                Label(runtime.gps.status(units: journal.preferences.units), systemImage: "location")
                if runtime.gps.denied {
                    Button("Open iPhone Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                }
            }
            if let message = runtime.activityMessage { Text(message) }
        }
        .font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var metrics: some View {
        let stats = WorkoutLiveStats(session: session, date: date, capture: runtime.capture ?? session.capture,
            distanceMeters: runtime.distanceMeters, currentSpeed: runtime.currentSpeed,
            speedDate: runtime.currentSpeedDate, currentHR: runtime.currentHR, units: journal.preferences.units,
            dimsStaleHeartRate: runtime.liveHeartRate)
        let reading = WorkoutDistanceReading(kilometers: stats.outdoor ? runtime.distanceMeters / 1000 : nil,
                                             units: journal.preferences.units)
        let missingDistance = stats.completed && reading.value == "—"
        let distanceValue = missingDistance ? (stats.outdoor ? "Not recorded" : "Add after") : reading.value
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: Space.x16)) : AnyLayout(HStackLayout(spacing: Space.x8))
        return VStack(spacing: 0) {
            hairline.frame(height: 1)
            layout {
                metric(value: distanceValue, unit: missingDistance ? "" : reading.unit,
                       label: stats.outdoor || stats.completed ? "Distance" : "Add after")
                    .accessibilityLabel("Distance")
                    .accessibilityValue(stats.outdoor
                        ? spokenMetricValue(distanceValue, unit: missingDistance ? "" : reading.unit) : "add after")
                // Indoors there is no GPS, so a Pace column could never have a value.
                if stats.outdoor {
                    metricDivider
                    metric(stats.pace)
                }
                metricDivider
                metric(stats.third)
            }
            .padding(.vertical, Space.x16).fixedSize(horizontal: false, vertical: true)
            hairline.frame(height: 1)
        }
    }

    private func metric(_ reading: WorkoutLiveStat) -> some View {
        metric(value: reading.value, unit: reading.unit, label: reading.label, dimmed: reading.dimmed)
    }

    private func metric(value: String, unit: String, label: String, dimmed: Bool = false) -> some View {
        VStack(spacing: Space.x4) {
            NumberWithUnit(value: value, unit: unit).lineLimit(1).minimumScaleFactor(0.6)
                .opacity(dimmed ? 0.4 : 1)
            Text(label).font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
        }
        .frame(maxWidth: .infinity).accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(spokenMetricValue(value, unit: unit) + (dimmed ? ", over 30 seconds old" : ""))
    }

    /// iOS 26+ hard efforts with live heart rate: the target and where the current reading is.
    /// The breathing cue above stays the main guide; hidden when medication affects heart rate.
    @ViewBuilder private var effortTarget: some View {
        let phase = session.phase(at: date).0
        if runtime.liveHeartRate, phase.isHard, !session.isPaused,
           session.elapsed(at: date) < session.totalSeconds,
           journal.preferences.medicationAffectsHeartRate != true {
            let target = LiveHeartRate.target(age: journal.profile.currentAge())
            let reading = runtime.currentHR.flatMap { $0.date >= session.startedAt && !LiveHeartRate.isStale($0, at: max(date, .now)) ? $0 : nil }
            let zone = reading.map { LiveHeartRate.zone($0.bpm, target: target) }
            let state: String = switch zone {
            case .below: "Below range"
            case .within: "In range"
            case .above: "Above range"
            case nil: "Waiting for a reading"
            }
            HStack(spacing: Space.x8) {
                Image(systemName: "heart").accessibilityHidden(true)
                (Text("Target \(target.lowerBound)–\(target.upperBound) bpm · ")
                    + Text(state).foregroundColor(zone == .within ? RunStyle.positiveText : RunStyle.primaryText))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
            .padding(.top, Space.x8)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Heart rate target")
            .accessibilityValue("\(target.lowerBound) to \(target.upperBound) beats per minute, \(state.lowercased())")
        }
    }

    private func spokenMetricValue(_ value: String, unit: String) -> String {
        guard value != "—" else { return "not available" }
        let spokenUnit: String = switch unit {
        case "mi": "miles"
        case "km": "kilometers"
        case "min/mi": "minutes per mile"
        case "min/km": "minutes per kilometer"
        case "bpm": "beats per minute"
        default: unit
        }
        return [value, spokenUnit].filter { !$0.isEmpty }.joined(separator: " ")
    }

    @ViewBuilder private var metricDivider: some View {
        if typeSize.isAccessibilitySize { hairline.frame(height: 1) }
        else { hairline.frame(width: 1) }
    }
    private var hairline: some View { Rectangle().fill(RunStyle.hairline(scheme)) }

    private var coachLine: some View {
        let completed = session.elapsed(at: date) >= session.totalSeconds
        let voice = session.options?.voice == true
        let cue = completed ? "Workout complete. Finish and save." : session.phase(at: date).0.cue
        let name = voice && !completed ? (session.options?.selectedCoach ?? .sarah).workoutTitle + " · " : ""
        let prefix = Text(name).font(.subheadline.weight(.semibold)).foregroundColor(RunStyle.primaryText)
        return HStack(alignment: .top, spacing: Space.x8) {
            Image(systemName: voice ? "speaker.wave.2" : "speaker.slash").accessibilityHidden(true)
            (prefix + Text(cue).foregroundColor(RunStyle.secondaryText))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(RunType.subheadline).foregroundStyle(RunStyle.secondaryText)
        .accessibilityElement(children: .combine)
    }
}

/// Presentation of the existing session clock and supplied phase snapshot only.
struct WorkoutSessionBar: View {
    let session: ActiveSession
    let date: Date
    var body: some View {
        let elapsed = session.elapsed(at: date)
        VStack(spacing: Space.x8) {
            IntervalBar(phases: session.phases, height: 8, progress: elapsed / max(1, session.totalSeconds))
            HStack {
                Text(WorkoutRecord.clock(elapsed))
                    .accessibilityLabel("Elapsed")
                    .accessibilityValue(WorkoutRecord.clock(elapsed))
                Spacer()
                Text("−\(WorkoutRecord.clock(max(0, session.totalSeconds - elapsed)))")
                    .accessibilityLabel("Remaining")
                    .accessibilityValue(WorkoutRecord.clock(max(0, session.totalSeconds - elapsed)))
            }.font(RunType.footnote).monospacedDigit().foregroundStyle(RunStyle.secondaryText)
        }
    }
}

private struct WorkoutCountdownAnchor: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = nextValue() ?? value
    }
}

struct WorkoutPhaseHero: View {
    let session: ActiveSession
    let date: Date
    var showsNext = true

    var body: some View {
        let phase = session.phase(at: date)
        let completed = session.elapsed(at: date) >= session.totalSeconds
        let remaining = WorkoutRecord.clock(ceil(max(0, phase.0.seconds - phase.1)))
        return VStack(spacing: Space.x8) {
            HStack(spacing: 10) {
                Circle().fill(dotColor(phase.0)).frame(width: 10, height: 10).accessibilityHidden(true)
                Text(completed ? "Done" : phase.0.title).font(.title2.bold())
                    .foregroundStyle(titleColor(phase.0, completed: completed))
            }
            HeroNumber(value: remaining, size: 144)
                .foregroundStyle(session.isPaused ? RunStyle.secondaryText : RunStyle.primaryText)
                .shadow(color: RunStyle.phaseGlow(phase.0.resolvedKind).opacity(session.isPaused ? 0.105 : 0.35), radius: 18)
                .anchorPreference(key: WorkoutCountdownAnchor.self, value: .bounds) { $0 }
                .accessibilityLabel("Time remaining in this phase").accessibilityValue(remaining)
            if !completed, showsNext {
                Text(nextTitle(after: phase.0)).font(RunType.subheadline).foregroundStyle(RunStyle.secondaryText)
            }
            phaseProgress(phase)
        }
        .frame(maxWidth: .infinity).multilineTextAlignment(.center)
        .backgroundPreferenceValue(WorkoutCountdownAnchor.self) { anchor in
            GeometryReader { geometry in
                if let anchor {
                    WorkoutPhaseGlow(kind: phase.0.resolvedKind, paused: session.isPaused)
                        .position(x: geometry[anchor].midX, y: geometry[anchor].midY)
                }
            }
            .allowsHitTesting(false).accessibilityHidden(true)
        }
    }

    private func dotColor(_ phase: WorkoutPhase) -> Color { RunStyle.phase(phase.resolvedKind) }
    private func titleColor(_ phase: WorkoutPhase, completed: Bool) -> Color {
        if session.isPaused { return RunStyle.secondaryText }
        return completed ? RunStyle.primaryText : RunStyle.phaseText(phase.resolvedKind)
    }
    private func nextTitle(after phase: WorkoutPhase) -> String {
        guard let index = session.phases.firstIndex(where: { $0.id == phase.id }),
              session.phases.indices.contains(index + 1) else { return "Next · Finish" }
        let next = session.phases[index + 1]
        return "Next · \(next.title) \(WorkoutRecord.clock(next.seconds))"
    }
    private func phaseProgress(_ phase: (WorkoutPhase, Double)) -> some View {
        let progress = min(1, max(0, phase.1 / max(1, phase.0.seconds)))
        let color = RunStyle.phase(phase.0.resolvedKind)
        return GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(RunStyle.graphite)
                Capsule().fill(color).frame(width: geometry.size.width * progress)
            }
        }
        .frame(width: 220, height: 4).accessibilityHidden(true)
    }
}

struct WorkoutLiveTitle: View {
    let session: ActiveSession
    let date: Date
    var body: some View {
        VStack(spacing: 2) {
            Text(WorkoutKind.displayName(session.kind.rawValue)).font(RunType.headline)
                .foregroundStyle(RunStyle.primaryText)
            Text(phasePosition).font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
        }.multilineTextAlignment(.center)
    }
    private var phasePosition: String {
        guard session.elapsed(at: date) < session.totalSeconds else { return "Complete" }
        let phase = session.phase(at: date).0
        let kind = phase.resolvedKind
        let matching = session.phases.filter { $0.resolvedKind == kind && $0.isHard == phase.isHard }
        guard kind == .walk || kind == .jog, matching.count >= 2,
              let index = matching.firstIndex(where: { $0.id == phase.id }) else { return phase.title }
        return "\(phase.isHard ? "Effort" : kind == .jog ? "Jog" : "Walk") \(index + 1) of \(matching.count)"
    }
}
