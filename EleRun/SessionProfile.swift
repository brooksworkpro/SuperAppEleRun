import SwiftUI

/// The same silhouette in Plan, setup, the running timer and the recorded replay.
/// Each block starts on its time boundary. Gaps are inset, so the cursor never drifts.
struct SessionProfile: View {
    let timeline: SessionTimeline
    var elapsed: Double? = nil
    var selected: Int? = nil
    @Environment(\.layoutDirection) private var direction

    var body: some View {
        let colors = timeline.steps.map { RunStyle.phase($0.phase.resolvedKind) }
        let glow = RunStyle.orange
        Canvas { context, size in
            guard timeline.duration > 0, size.width > 0, size.height > 0 else { return }
            let compact = size.height < 42
            let top = elapsed == nil ? 1.0 : 7.0
            let base = size.height - 1
            let seconds = elapsed.map { max(0, min(timeline.duration, $0)) }
            let x = size.width * (seconds ?? 0) / timeline.duration

            if !compact {
                var guides = Path()
                for tick in 1..<4 {
                    let x = size.width * CGFloat(tick) / 4
                    guides.move(to: CGPoint(x: x, y: top))
                    guides.addLine(to: CGPoint(x: x, y: base))
                }
                context.stroke(guides, with: .color(.white.opacity(0.17)),
                               style: StrokeStyle(lineWidth: 0.7, dash: [2, 4]))
            }

            for step in timeline.steps {
                let left = size.width * step.start / timeline.duration
                let width = size.width * step.duration / timeline.duration
                let gap = min(compact ? 2 : 3, width * 0.24)
                let height = max(1, (base - top) * step.height)
                let rect = CGRect(x: left + gap / 2, y: base - height, width: width - gap, height: height)
                let radius = min(4, rect.width / 3, rect.height / 3)
                let path = Path(roundedRect: rect, cornerRadius: radius)
                let color = colors[step.id]
                let active = selected == step.id
                let dim = selected != nil && !active
                let strength = active ? 1.0 : dim ? 0.58 : 0.9
                var layer = context
                layer.clip(to: path)
                layer.fill(path, with: .linearGradient(
                    Gradient(colors: [color.opacity(strength), color.opacity(strength * (compact ? 0.48 : 0.13))]),
                    startPoint: CGPoint(x: 0, y: rect.minY), endPoint: CGPoint(x: 0, y: base)))
                let lip = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: compact ? 1.75 : 3)
                layer.fill(Path(lip), with: .color(color))
                if active {
                    layer.stroke(path, with: .color(.white.opacity(0.88)), lineWidth: 2.6)
                }
                if seconds != nil, x < rect.maxX {
                    let future = CGRect(x: x, y: 0, width: size.width - x, height: size.height)
                    layer.fill(Path(future), with: .color(.black.opacity(0.51)))
                }
            }
            if let seconds {
                let index = timeline.step(at: seconds)?.id
                let color = index.map { colors[$0] } ?? glow
                let line = Path(CGRect(x: x - 1, y: top, width: 2, height: base - top))
                context.stroke(line, with: .color(.black.opacity(0.65)), lineWidth: 2)
                context.fill(line, with: .color(.white))
                let dot = CGPoint(x: x, y: top)
                context.fill(Path(ellipseIn: CGRect(x: x - 14, y: top - 14, width: 28, height: 28)),
                             with: .radialGradient(Gradient(colors: [color, .clear]), center: dot,
                                                   startRadius: 1, endRadius: 14))
                context.fill(Path(ellipseIn: CGRect(x: x - 4, y: top - 4, width: 8, height: 8)),
                             with: .color(.white))
            }
        }
        .scaleEffect(x: direction == .rightToLeft ? -1 : 1, y: 1)
        .accessibilityHidden(true)
    }
}

/// Only previews and replays opt in. A gesture can never seek a live workout.
struct TimelineScrubber<Content: View>: View {
    @Environment(\.layoutDirection) private var direction
    let seek: (Double) -> Void
    @ViewBuilder var content: Content

    var body: some View {
        GeometryReader { geometry in
            let width = max(1, geometry.size.width)
            content.frame(width: width, height: geometry.size.height)
                .contentShape(Rectangle())
                .onTapGesture(coordinateSpace: .local) { point in
                    seek(fraction(point.x / width))
                }
                .simultaneousGesture(DragGesture(minimumDistance: 10, coordinateSpace: .local).onChanged { value in
                    guard abs(value.translation.width) > abs(value.translation.height) else { return }
                    seek(fraction(value.location.x / width))
                })
        }
    }

    private func fraction(_ value: CGFloat) -> Double {
        min(1, max(0, direction == .rightToLeft ? 1 - value : value))
    }
}

struct SessionPreview: View {
    let phases: [WorkoutPhase]
    @State private var index = 0
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let timeline = SessionTimeline(phases)
        if let step = timeline.steps.indices.contains(index) ? timeline.steps[index] : timeline.steps.first {
            VStack(alignment: .leading, spacing: Space.x12) {
                HStack {
                    Text("Session preview").font(RunType.headline)
                    Spacer()
                    Text("\(step.id + 1) / \(timeline.steps.count)").font(RunType.footnote)
                        .foregroundStyle(RunStyle.secondaryText).monospacedDigit()
                        .accessibilityLabel("Phase \(step.id + 1) of \(timeline.steps.count)")
                }
                TimelineScrubber { fraction in
                    index = timeline.step(at: timeline.time(at: fraction))?.id ?? 0
                } content: {
                    SessionProfile(timeline: timeline, selected: step.id)
                }
                .frame(height: 72)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Workout phases")
                .accessibilityValue("\(timeline.position(of: step)), \(range(step)). \(step.phase.cue)")
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment: index = min(step.id + 1, timeline.steps.count - 1)
                    case .decrement: index = max(step.id - 1, 0)
                    @unknown default: break
                    }
                }
                .accessibilityIdentifier("workout.timeline")
                let layout = typeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.x4))
                    : AnyLayout(HStackLayout(spacing: Space.x8))
                layout {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(timeline.position(of: step)).font(.title3.bold())
                            .foregroundStyle(RunStyle.phaseText(step.phase.resolvedKind))
                        Text(range(step)).font(RunType.footnote).monospacedDigit()
                            .foregroundStyle(RunStyle.secondaryText)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    HStack(spacing: Space.x8) {
                        arrow(next: false, enabled: step.id > 0) { index = step.id - 1 }
                        arrow(next: true, enabled: step.id + 1 < timeline.steps.count) { index = step.id + 1 }
                    }
                }
                Text(step.phase.cue).font(RunType.subheadline)
                    .foregroundStyle(RunStyle.primaryText).fixedSize(horizontal: false, vertical: true)
            }
            .onChange(of: phases) { _, _ in index = 0 }
        }
    }

    private func range(_ step: SessionTimeline.Step) -> String {
        "\(WorkoutRecord.clock(step.start.rounded())) – \(WorkoutRecord.clock(step.end.rounded()))"
    }

    private func arrow(next: Bool, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: next ? "chevron.forward" : "chevron.backward")
                .font(.body.weight(.semibold)).frame(width: 44, height: 44)
                .background(RunStyle.elevated, in: Circle())
                .overlay(Circle().strokeBorder(RunStyle.border))
        }
        .buttonStyle(.plain).disabled(!enabled).opacity(enabled ? 1 : RunOpacity.disabled)
        .accessibilityLabel(next ? "Next phase" : "Previous phase")
    }
}
