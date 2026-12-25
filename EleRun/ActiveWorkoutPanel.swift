import SwiftUI
import UIKit

struct ActiveWorkoutPanel: View {
    @Environment(EleRunStore.self) private var journal
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var typeSize
    let session: ActiveSession
    let date: Date
    private var runtime: WorkoutRuntime { journal.runtime }
    @State private var selectedMetric: String?
    @State private var rowsHeight: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let stats = liveStats
        let readings = metricReadings(stats)
        let focus = readings.first { $0.label == selectedMetric }?.prominent(in: session, at: date)
        let trace = focus?.label == "Pace" && !journal.safetyHold ? stats.paceTrace : nil
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 0) {
                    WorkoutSessionBar(session: session, date: date, pace: trace, units: stats.units)
                        .staysBesideCountdown()
                    // Large text fills the screen, so the countdown comes before the notes.
                    if !typeSize.isAccessibilitySize { status.padding(.top, Space.x12).staysBesideCountdown() }
                    Spacer(minLength: Space.x8)
                    WorkoutPhaseHero(session: session, date: date, focus: focus,
                                     paceDifference: trace?.difference(units: stats.units),
                                     // 64 for the padding, gaps and progress line, 24 for the fade above the controls.
                                     room: geometry.size.height - rowsHeight - 88)
                    if typeSize.isAccessibilitySize { status.padding(.vertical, Space.x12) }
                    Spacer(minLength: Space.x8)
                    if !journal.safetyHold, !stats.completed, let reading = runtime.ghostReading(at: max(date, stats.now)) {
                        let label = session.isPaused ? "Paused" : reading.label
                        HStack(spacing: Space.x8) {
                            Image(systemName: "figure.run").foregroundStyle(RunStyle.accentText)
                            Text("Ghost · \(label)").font(RunType.subheadline).monospacedDigit()
                            Spacer(minLength: 0)
                            Button { runtime.removeGhost() } label: {
                                Image(systemName: "xmark.circle").frame(width: 44, height: 44)
                            }.accessibilityLabel("Remove Ghost comparison")
                        }.accessibilityIdentifier("workout.ghostGap").staysBesideCountdown()
                    }
                    metrics(readings, completed: stats.completed).staysBesideCountdown()
                    coachLine.padding(.top, Space.x16)
                    effortTarget
                }
                .frame(minHeight: max(0, geometry.size.height - 40))
                .padding(20)
            }.scrollBounceBehavior(.basedOnSize)
                .onPreferenceChange(CountdownNeighborsKey.self) { rowsHeight = $0 }
                .onChange(of: session.id) { _, _ in selectedMetric = nil }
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
                let needsSettings = runtime.gps.denied || !runtime.gps.hasPreciseLocation
                Label(session.isPaused && !needsSettings ? "GPS distance paused"
                      : runtime.gps.status(units: journal.preferences.units), systemImage: "location")
                if needsSettings {
                    Button("Open iPhone Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }.foregroundStyle(RunStyle.accentText).minimumTapTarget()
                }
            }
            if let message = runtime.activityMessage { Text(message) }
        }
        .font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var liveStats: WorkoutLiveStats {
        WorkoutLiveStats(session: session, date: date, capture: runtime.capture ?? session.capture,
            distanceMeters: runtime.distanceMeters, currentSpeed: runtime.currentSpeed,
            speedDate: runtime.currentSpeedDate, currentHR: runtime.currentHR, units: journal.preferences.units,
            dimsStaleHeartRate: runtime.liveHeartRate)
    }

    private func metricReadings(_ stats: WorkoutLiveStats) -> [WorkoutLiveStat] {
        let reading = WorkoutDistanceReading(kilometers: stats.outdoor ? runtime.distanceMeters / 1000 : nil,
                                             units: journal.preferences.units)
        let missing = stats.completed && reading.value == "—"
        let distance = WorkoutLiveStat(value: missing ? (stats.outdoor ? "Not recorded" : "Add after") : reading.value,
                                       unit: missing ? "" : reading.unit,
                                       label: stats.outdoor || stats.completed ? "Distance" : "Add after")
        return stats.outdoor ? [distance, stats.pace, stats.third] : [distance, stats.third]
    }

    private func metrics(_ readings: [WorkoutLiveStat], completed: Bool) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: Space.x8)) : AnyLayout(HStackLayout(spacing: Space.x8))
        return layout {
            ForEach(readings, id: \.label) { reading in
                if !completed && (reading.value != "—" || selectedMetric == reading.label) {
                    let selected = selectedMetric == reading.label
                    Button {
                        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) {
                            selectedMetric = selected ? nil : reading.label
                        }
                    } label: {
                        metric(reading, selected: selected, interactive: true)
                    }.buttonStyle(.plain)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                        .accessibilityHint(selected ? "Show the phase countdown" : reading.label == "Pace"
                            ? "Enlarge pace and compare matching intervals when GPS is available"
                            : "Enlarge between phase changes")
                } else {
                    metric(reading, selected: false, interactive: false)
                }
            }
        }.fixedSize(horizontal: false, vertical: true)
    }

    private func metric(_ reading: WorkoutLiveStat, selected: Bool, interactive: Bool) -> some View {
        let indoorDistance = session.options?.mode != .outdoor && ["Distance", "Add after"].contains(reading.label)
        let spoken = indoorDistance ? "add after" : spokenMetricValue(reading.value, unit: reading.unit)
        let box = RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
        return VStack(spacing: Space.x4) {
            Text(reading.value).font(RunType.stat).monospacedDigit().lineLimit(1).minimumScaleFactor(0.55)
                .opacity(reading.dimmed ? 0.4 : 1)
            if !reading.unit.isEmpty {
                Text(reading.unit).font(RunType.caption).foregroundStyle(RunStyle.secondaryText)
            }
            HStack(spacing: 3) {
                Text(reading.label)
                if interactive {
                    Image(systemName: selected ? "arrow.down.right.and.arrow.up.left" :
                            reading.label == "Pace" ? "chart.xyaxis.line" : "arrow.up.left.and.arrow.down.right")
                        .font(.caption2)
                }
            }.font(RunType.caption).foregroundStyle(selected ? RunStyle.accentText : RunStyle.secondaryText)
        }
        .multilineTextAlignment(.center).padding(.horizontal, 3).padding(.vertical, Space.x8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(selected ? RunStyle.orange.opacity(0.13) : RunStyle.surface, in: box)
        .overlay(box.strokeBorder(selected ? RunStyle.accentText : RunStyle.border))
        .contentShape(box).accessibilityElement(children: .ignore)
        .accessibilityLabel(indoorDistance ? "Distance" : reading.label)
        .accessibilityValue(spoken + (reading.dimmed ? ", over 30 seconds old" : ""))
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
    var pace: PaceTrace? = nil
    var units: RunUnits = .imperial
    var body: some View {
        let elapsed = session.elapsed(at: date)
        VStack(spacing: Space.x8) {
            if let pace {
                PaceTraceView(trace: pace, units: units)
            } else {
                SessionProfile(timeline: SessionTimeline(session.phases), elapsed: elapsed)
                    .frame(height: 48)
                    .accessibilityRepresentation {
                        Text(TodayPhaseSummary.text(session.phases)).accessibilityLabel("Workout phases")
                            .accessibilityValue(TodayPhaseSummary.text(session.phases))
                    }
            }
            let remaining = WorkoutRecord.clock(max(0, session.totalSeconds - elapsed))
            let active = WorkoutRecord.clock(elapsed)
            Group {
                if pace != nil {
                    ViewThatFits(in: .horizontal) {
                        HStack {
                            Text("Elapsed \(active)").fixedSize()
                            Spacer()
                            Text("Remaining \(remaining)").fixedSize()
                        }
                        VStack(alignment: .leading, spacing: Space.x4) {
                            Text("Elapsed \(active)")
                            Text("Remaining \(remaining)")
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }.fixedSize(horizontal: false, vertical: true)
                } else {
                    HStack {
                        Text(active).accessibilityLabel("Elapsed").accessibilityValue(active)
                        Spacer()
                        Text("−\(remaining)").accessibilityLabel("Remaining").accessibilityValue(remaining)
                    }
                }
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

/// The heights of the rows that share a workout screen with the countdown.
struct CountdownNeighborsKey: PreferenceKey {
    static var defaultValue: CGFloat { 0 }
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value += nextValue() }
}

extension View {
    /// In a short window (iPhone SE, iPhone Duo open) the countdown gets smaller so this row stays in view.
    func staysBesideCountdown() -> some View {
        background {
            GeometryReader { Color.clear.preference(key: CountdownNeighborsKey.self, value: $0.size.height) }
        }
    }
}

struct WorkoutPhaseHero: View {
    let session: ActiveSession
    let date: Date
    var showsNext = true
    var focus: WorkoutLiveStat? = nil
    var paceDifference: Int? = nil
    /// The height left for the number.
    var room: CGFloat = .infinity
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .largeTitle) private var clockSize = 136.0

    var body: some View {
        let phase = session.phase(at: date)
        let completed = session.elapsed(at: date) >= session.totalSeconds
        let remaining = WorkoutRecord.clock(ceil(max(0, phase.0.seconds - phase.1)))
        return VStack(spacing: Space.x8) {
            HStack(spacing: 10) {
                Circle().fill(dotColor(phase.0)).frame(width: 10, height: 10).accessibilityHidden(true)
                Text(completed ? "Done" : phase.0.title).font(.title2.bold())
                    .foregroundStyle(titleColor(phase.0, completed: completed))
            }.staysBesideCountdown()
            Group {
                if let focus {
                    VStack(spacing: 0) {
                        Text(focusTitle(focus)).font(RunType.subheadline)
                            .fixedSize(horizontal: false, vertical: true).staysBesideCountdown()
                        number(focus.value, scale: 0.8)
                    }.accessibilityElement(children: .combine)
                } else {
                    number(remaining)
                        .accessibilityLabel("Time remaining in this phase").accessibilityValue(remaining)
                }
            }
            .foregroundStyle(session.isPaused && !completed ? RunStyle.secondaryText : RunStyle.primaryText)
            .shadow(color: RunStyle.phaseGlow(phase.0.resolvedKind).opacity(session.isPaused ? 0.105 : 0.35), radius: 18)
            .anchorPreference(key: WorkoutCountdownAnchor.self, value: .bounds) { $0 }
            if focus != nil {
                Text("\(remaining) left").font(.title2.bold()).monospacedDigit()
                    .accessibilityLabel("Time remaining in this phase").accessibilityValue(remaining)
                    .staysBesideCountdown()
            }
            if !completed, showsNext {
                let soon = !session.isPaused && phase.0.seconds - phase.1 <= 10
                Text(nextTitle(after: phase.0))
                    .font(.subheadline.weight(soon ? .bold : .medium))
                    .foregroundStyle(soon ? RunStyle.primaryText : RunStyle.secondaryText)
                    .padding(.horizontal, Space.x12).padding(.vertical, Space.x4)
                    .background(soon ? RunStyle.elevated : .clear, in: Capsule()).staysBesideCountdown()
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

    private func focusTitle(_ focus: WorkoutLiveStat) -> String {
        let title = "\(focus.label) \(focus.unit)"
        guard let paceDifference else { return title }
        if paceDifference == 0 { return "\(title) · Same pace" }
        let gap = Duration.seconds(abs(paceDifference)).formatted(.units(allowed: [.minutes, .seconds], width: .abbreviated))
        return "\(title) · \(gap) \(paceDifference < 0 ? "faster" : "slower")"
    }

    private func number(_ value: String, scale: Double = 1) -> some View {
        // A line is 1.2 times its font size. Large text scrolls instead.
        let limit = typeSize.isAccessibilitySize ? .infinity : max(72, room / 1.2)
        return Text(value).font(.system(size: min(clockSize * scale, limit), weight: .light))
            .monospacedDigit().lineLimit(1).minimumScaleFactor(0.24)
    }

    private func dotColor(_ phase: WorkoutPhase) -> Color { RunStyle.phase(phase.resolvedKind) }
    private func titleColor(_ phase: WorkoutPhase, completed: Bool) -> Color {
        if completed { return RunStyle.positiveText }
        return session.isPaused ? RunStyle.secondaryText : RunStyle.phaseText(phase.resolvedKind)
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
