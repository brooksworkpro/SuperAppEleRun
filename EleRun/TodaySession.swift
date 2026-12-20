import SwiftUI

extension TodayReading {
    /// Keep the complete phase descriptions in the preview. The overview
    /// surfaces the actual work in the plan, including shorter final repeats.
    static func sessionFocus(_ plan: TrainingPlan) -> String {
        let hard = plan.phases.filter(\.isHard)
        if !hard.isEmpty {
            let duration = PlanPhasePresentation.duration(hard.reduce(0) { $0 + $1.seconds })
            return "\(hard.count) \(hard.count == 1 ? "effort" : "efforts") · \(duration) hard"
        }
        let jogs = plan.phases.filter { $0.resolvedKind == .jog }
        if !jogs.isEmpty {
            let duration = PlanPhasePresentation.duration(plan.jogSeconds)
            return jogs.count == 1 ? "\(duration) jogging" : "\(duration) across \(jogs.count) jogs"
        }
        return "\(PlanPhasePresentation.duration(plan.mainSeconds)) steady walking"
    }
}

/// The landing panel uses the workout's actual timeline, including any
/// adjustments. A preview opens the plan. Starting always goes through setup.
struct TodaySessionBrief: View {
    let plan: TrainingPlan
    let now: Date
    let preview: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: Space.x12) {
            let end = now.addingTimeInterval(plan.totalSeconds).formatted(date: .omitted, time: .shortened)
            ViewThatFits(in: .horizontal) {
                HStack {
                    TodaySignature().fixedSize()
                    Spacer(minLength: Space.x8)
                    Text("Finish around \(end)").fixedSize()
                }
                VStack(alignment: .leading, spacing: Space.x4) {
                    TodaySignature()
                    Text("Finish around \(end)")
                }
            }.font(RunType.footnote).foregroundStyle(RunStyle.climbText)
            Button(action: preview) {
                VStack(alignment: .leading, spacing: Space.x8) {
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .firstTextBaseline) {
                            title.fixedSize()
                            Spacer(minLength: Space.x8)
                            duration.fixedSize()
                        }
                        VStack(alignment: .leading, spacing: Space.x4) { title; duration }
                    }
                    SessionProfile(timeline: SessionTimeline(plan.phases)).frame(height: 34)
                    let footer = typeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.x4))
                        : AnyLayout(HStackLayout(spacing: Space.x8))
                    footer {
                        Text(TodayReading.sessionFocus(plan))
                        if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
                        HStack(spacing: Space.x4) {
                            Text("Preview")
                            Image(systemName: "chevron.forward").font(.caption.bold())
                        }.foregroundStyle(RunStyle.primaryText)
                    }.font(RunType.footnote).foregroundStyle(RunStyle.climbText)
                }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }.buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Preview \(WorkoutKind.displayName(plan.title)), \(plan.minutes) minutes")
                .accessibilityValue(PlanPhasePresentation.spokenSummary(plan.phases))
                .accessibilityIdentifier("today.previewSession")
        }.fixedSize(horizontal: false, vertical: true)
    }

    private var title: some View { ClimbTitle(WorkoutKind.displayName(plan.title)) }
    private var duration: some View {
        Text("\(plan.minutes) min").font(.title3.bold()).monospacedDigit()
            .foregroundStyle(RunStyle.onGlass(RunStyle.accentText))
    }
}

struct TodaySignature: View {
    var body: some View {
        HStack(spacing: Space.x8) {
            SprintMark(height: 15)
            Text("Elevate your run").fontWeight(.semibold).foregroundStyle(RunStyle.primaryText)
        }
    }
}

struct TodayActiveBrief: View {
    let session: ActiveSession
    let date: Date
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let elapsed = session.elapsed(at: date)
        let (phase, into) = session.phase(at: date)
        let finished = elapsed >= session.totalSeconds
        let state = finished ? "Complete" : session.isPaused
            ? (session.autoPaused == true ? "Auto-paused" : "Paused") : "In progress"
        let remaining = WorkoutRecord.clock(ceil(max(0, phase.seconds - into)))
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.x4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Space.x12))
        return VStack(alignment: .leading, spacing: Space.x8) {
            Text("\(state) · \(WorkoutKind.displayName(session.plan?.title ?? session.kind.rawValue))")
                .font(RunType.footnote).foregroundStyle(RunStyle.climbText)
            layout {
                ClimbTitle(finished ? "Ready to save" : phase.title)
                    .frame(maxWidth: .infinity, alignment: .leading)
                ClimbTitle(finished ? WorkoutRecord.clock(elapsed) : remaining).monospacedDigit()
                    .accessibilityLabel(finished ? "Active time \(WorkoutRecord.clock(elapsed))" : "\(remaining) left in this phase")
            }
            SessionProfile(timeline: SessionTimeline(session.phases), elapsed: elapsed).frame(height: 42)
            Text("\(WorkoutRecord.clock(elapsed)) of \(WorkoutRecord.clock(session.totalSeconds))")
                .font(RunType.footnote).foregroundStyle(RunStyle.climbText)
        }.accessibilityElement(children: .combine)
    }
}

struct TodayStartLabel: View {
    let mode: RecordingMode
    var body: some View {
        Label(mode == .outdoor ? "Start outdoor workout" : "Start indoor workout", systemImage: "play.fill")
    }
}

/// Shared controls keep the active session and the plan in the same place.
struct TodaySessionContent<Header: View>: View {
    let why: TodayReading.Why
    let active: Bool
    let mode: RecordingMode
    @Binding var showsWhy: Bool
    let open: (TodayDestination) -> Void
    @ViewBuilder let header: Header
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: Space.x12) {
            header
            if why.showsCardio { cardioLine(why) }
            if why.showsReason { reasonLine(why) }
            Button { open(.workout) } label: {
                if active {
                    Label("Return to workout", systemImage: "timer")
                } else {
                    TodayStartLabel(mode: mode)
                }
            }.buttonStyle(ClimbButtonStyle()).accessibilityIdentifier("today.start")
            links(why)
            if showsWhy, why.hasMore {
                if !why.showsCardio { cardioLine(why) }
                if !why.showsReason { reasonLine(why) }
            }
        }
    }

    private func cardioLine(_ why: TodayReading.Why) -> some View {
        Label(why.cardio, systemImage: "heart")
            .font(RunType.footnote).foregroundStyle(RunStyle.primaryText)
            .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("today.phase")
    }
    private func reasonLine(_ why: TodayReading.Why) -> some View {
        Label(why.reason, systemImage: "bubble.left")
            .font(RunType.footnote).foregroundStyle(RunStyle.climbText)
            .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("today.reason")
    }
    private func links(_ why: TodayReading.Why) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(spacing: Space.x16))
        return layout {
            if why.hasMore {
                Button {
                    withAnimation(reduceMotion ? nil : .snappy(duration: 0.25)) { showsWhy.toggle() }
                } label: {
                    HStack(spacing: Space.x4) {
                        Text("Why this session")
                        Image(systemName: showsWhy ? "chevron.up" : "chevron.down").font(.caption.bold()).accessibilityHidden(true)
                    }.stackedTapTarget(typeSize.isAccessibilitySize)
                }.accessibilityValue(showsWhy ? "Open" : "Closed").accessibilityIdentifier("today.why")
            }
            if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
            Button { open(.options) } label: {
                Label("Options", systemImage: "slider.horizontal.3").stackedTapTarget(typeSize.isAccessibilitySize)
            }.accessibilityIdentifier("today.options")
        }.font(RunType.subheadline).foregroundStyle(RunStyle.primaryText).buttonStyle(.plain)
            .padding(.top, typeSize.isAccessibilitySize ? 0 : Space.x4)
    }
}
