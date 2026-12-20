import SwiftUI

/// A single local playback position drives the route, pulse, clock and phases.
/// No location manager, timer session, voice coach or Health access.
struct WorkoutReplayView: View {
    let replay: WorkoutReplay
    let units: RunUnits
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .largeTitle) private var clockSize = 68.0
    @State private var elapsed = 0.0
    @State private var playing = false
    private var timeline: SessionTimeline { replay.timeline }
    private var atEnd: Bool { elapsed >= timeline.duration }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Space.x12) {
                    if let step = timeline.step(at: elapsed) {
                        title(step)
                        if replay.hasRoute {
                            ReplayRoute(replay: replay, elapsed: elapsed)
                                .frame(height: replay.pulses.isEmpty ? 238 : 182).padding(Space.x12)
                                .background(RunStyle.surface, in: RoundedRectangle(cornerRadius: Radius.card))
                        }
                        if replay.showsGPSDistance || !replay.pulses.isEmpty {
                            readings
                        } else if !replay.hasRoute {
                            Text(step.phase.cue).font(RunType.headline).multilineTextAlignment(.center)
                                .frame(maxWidth: .infinity, minHeight: 100).emberCard(accentTop: true)
                        }
                        if let pace = replay.paceTrace(at: elapsed) {
                            PaceTraceView(trace: pace, units: units, replay: true)
                                .emberCard(padding: Space.x12)
                        }
                        if !replay.pulses.isEmpty {
                            ReplayPulse(pulses: replay.pulses, elapsed: elapsed, duration: timeline.duration)
                                .frame(height: 52)
                        }
                        Text(note).font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }.padding(Space.x20).background(alignment: .top) { AmbientGlow() }
            }.scrollBounceBehavior(.basedOnSize)
                .navigationTitle("Workout replay").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
                .safeAreaInset(edge: .bottom, spacing: 0) { transport }
        }
        .emberScreen()
        .onChange(of: scenePhase) { _, phase in if phase != .active { playing = false } }
        .onDisappear { playing = false }
        .task(id: playing) { if playing { await play() } }
    }

    private func title(_ step: SessionTimeline.Step) -> some View {
        VStack(spacing: Space.x4) {
            Text(timeline.position(of: step)).font(.title2.bold())
                .foregroundStyle(RunStyle.phaseText(step.phase.resolvedKind))
                .multilineTextAlignment(.center)
            Text(WorkoutRecord.clock(elapsed)).font(.system(size: clockSize, weight: .light))
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.55)
                .accessibilityLabel("Recorded active time").accessibilityValue(WorkoutRecord.clock(elapsed))
        }
    }

    private var readings: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Space.x24) { values }
            VStack(spacing: Space.x12) { values }
        }
    }

    @ViewBuilder private var values: some View {
        if replay.showsGPSDistance {
            let km = replay.fix(at: elapsed)?.meters.map { $0 / 1000 }
            reading("GPS distance", value: TodayWorkoutReading.distance(km, units: units))
        }
        if !replay.pulses.isEmpty {
            reading("Heart rate", value: replay.pulse(at: elapsed).map { "\($0) bpm" } ?? "—")
        }
    }

    private func reading(_ name: String, value: String) -> some View {
        VStack(spacing: Space.x4) {
            Text(value).font(.title2.weight(.semibold)).monospacedDigit()
            Text(name).font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
        }.accessibilityElement(children: .ignore)
            .accessibilityLabel(name).accessibilityValue(value == "—" ? "Unavailable" : value)
    }

    private var note: String {
        if replay.hasRoute || !replay.pulses.isEmpty {
            return "Drag the timeline to explore your recording. Pauses are skipped and missing readings stay blank."
        }
        return "Drag the timeline to review your recorded phases. Pauses are skipped."
    }

    private var transport: some View {
        VStack(spacing: Space.x8) {
            TimelineScrubber { fraction in
                seek(timeline.time(at: fraction))
            } content: {
                SessionProfile(timeline: timeline, elapsed: elapsed)
            }
            .frame(height: 60)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Replay position")
            .accessibilityValue("\(WorkoutRecord.clock(elapsed)) of \(WorkoutRecord.clock(timeline.duration))")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: seek(elapsed + 15)
                case .decrement: seek(elapsed - 15)
                @unknown default: break
                }
            }
            .accessibilityIdentifier("workout.replay.position")
            HStack {
                Text(WorkoutRecord.clock(elapsed))
                Spacer()
                Text(WorkoutRecord.clock(timeline.duration))
            }.font(RunType.caption).foregroundStyle(RunStyle.secondaryText).monospacedDigit()
            HStack(spacing: Space.x32) {
                Button { seek(previous) } label: {
                    Image(systemName: "backward.end.fill").frame(width: 52, height: 52)
                }.accessibilityLabel("Previous phase").disabled(previous >= elapsed)
                Button {
                    if atEnd { elapsed = 0 }
                    playing.toggle()
                } label: {
                    Image(systemName: playing ? "pause.fill" : atEnd ? "arrow.counterclockwise" : "play.fill")
                        .foregroundStyle(RunStyle.actionLabel)
                        .frame(width: 64, height: 64).background(RunStyle.orange, in: Circle())
                }
                .accessibilityLabel(playing ? "Pause replay" : atEnd ? "Replay from start" : "Play replay")
                .accessibilityIdentifier("workout.replay.play")
                Button { seek(next) } label: {
                    Image(systemName: "forward.end.fill").frame(width: 52, height: 52)
                }.accessibilityLabel("Next phase").disabled(atEnd)
            }.font(.title2).buttonStyle(.plain)
        }
        .padding(.horizontal, Space.x20).padding(.vertical, Space.x12)
        .background { CanvasBarBackground() }
    }

    private var previous: Double {
        guard let step = timeline.step(at: elapsed) else { return 0 }
        if atEnd { return step.start }
        return timeline.steps[max(0, step.id - 1)].start
    }
    private var next: Double {
        timeline.step(at: elapsed)?.end ?? timeline.duration
    }

    private func seek(_ time: Double) {
        playing = false
        elapsed = min(timeline.duration, max(0, time))
    }

    /// A full session in about 30 seconds. Manual controls work without playing.
    /// With Reduce Motion, user-initiated playback advances in discrete steps.
    private func play() async {
        let start = ContinuousClock.now
        let from = elapsed
        let rate = max(1, timeline.duration / 30)
        while playing && !Task.isCancelled {
            do { try await Task.sleep(for: .milliseconds(reduceMotion ? 500 : 66)) }
            catch { return }
            guard playing, !Task.isCancelled, scenePhase == .active else { return }
            let delta = start.duration(to: .now).components
            let seconds = Double(delta.seconds) + Double(delta.attoseconds) / 1e18
            elapsed = min(timeline.duration, from + seconds * rate)
            if atEnd { playing = false }
        }
    }
}

struct ReplayRoute: View {
    let replay: WorkoutReplay
    let elapsed: Double

    var body: some View {
        let colors = Dictionary(uniqueKeysWithValues: [PhaseKind.walk, .jog, .warmUp, .coolDown].map {
            ($0, RunStyle.routePhase($0))
        })
        let fix = replay.fix(at: elapsed)
        Canvas { context, size in
            let scale = min(size.width, size.height) - 28
            func point(_ fix: WorkoutReplay.Fix) -> CGPoint {
                CGPoint(x: size.width / 2 + (fix.coordinate.x - 0.5) * scale,
                        y: size.height / 2 + (fix.coordinate.y - 0.5) * scale)
            }
            var ahead = Path()
            var paths: [PhaseKind: Path] = [:]
            for (a, b) in zip(replay.fixes, replay.fixes.dropFirst()) where b.connected {
                if b.time > elapsed {
                    ahead.move(to: point(a))
                    ahead.addLine(to: point(b))
                } else {
                    paths[b.kind, default: Path()].move(to: point(a))
                    paths[b.kind, default: Path()].addLine(to: point(b))
                }
            }
            context.stroke(ahead, with: .color(.white.opacity(0.23)), style: StrokeStyle(lineWidth: 3, lineCap: .round))
            for kind in [PhaseKind.warmUp, .coolDown, .walk, .jog] {
                guard let path = paths[kind], let color = colors[kind] else { continue }
                context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: 4, lineCap: .round))
            }
            if let fix {
                let center = point(fix)
                let color = colors[fix.kind] ?? .white
                context.fill(Path(ellipseIn: CGRect(x: center.x - 14, y: center.y - 14, width: 28, height: 28)),
                             with: .color(color.opacity(0.36)))
                let dot = Path(ellipseIn: CGRect(x: center.x - 6, y: center.y - 6, width: 12, height: 12))
                context.fill(dot, with: .color(color))
                context.stroke(dot, with: .color(.white), lineWidth: 3)
            }
        }
        .accessibilityElement(children: .ignore).accessibilityLabel("Recorded route")
        .accessibilityValue(fix == nil ? "No location at this time" : "GPS position recorded")
    }
}

struct ReplayPulse: View {
    let pulses: [WorkoutReplay.Pulse]
    let elapsed: Double
    let duration: Double
    @Environment(\.layoutDirection) private var direction

    var body: some View {
        let color = RunStyle.goal
        Canvas { context, size in
            guard let first = pulses.first, duration > 0 else { return }
            var low = first.bpm, high = first.bpm
            for pulse in pulses {
                low = min(low, pulse.bpm)
                high = max(high, pulse.bpm)
            }
            let cursor = size.width * elapsed / duration
            var path = Path()
            var dots = Path()
            for pulse in pulses {
                let y = (high + 5 - pulse.bpm) / (high - low + 10) * size.height
                let point = CGPoint(x: size.width * pulse.time / duration, y: y)
                if pulse.connected { path.addLine(to: point) } else { path.move(to: point) }
                dots.addEllipse(in: CGRect(x: point.x - 1, y: y - 1, width: 2, height: 2))
            }
            let trace = path.strokedPath(StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
            context.fill(trace, with: .color(color.opacity(0.35)))
            context.fill(dots, with: .color(color.opacity(0.50)))
            var past = context
            past.clip(to: Path(CGRect(x: 0, y: 0, width: cursor, height: size.height)))
            past.fill(trace, with: .color(color))
            past.fill(dots, with: .color(color))
            context.fill(Path(CGRect(x: cursor - 0.75, y: 0, width: 1.5, height: size.height)), with: .color(.white))
        }
        .scaleEffect(x: direction == .rightToLeft ? -1 : 1, y: 1)
        .accessibilityHidden(true)
    }
}
