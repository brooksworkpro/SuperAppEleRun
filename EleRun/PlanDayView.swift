import SwiftUI

struct PlanDayView: View {
    @Environment(EleRunStore.self) private var store
    let date: Date
    let scheduled: Bool
    @State private var workout = false
    private var plan: TrainingPlan { store.state.finishedPlan(on: date) ?? store.trainingPlan(at: date) }
    private var today: Bool { Calendar.current.isDateInToday(date) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                header
                if scheduled {
                    if plan.adjustment != .symptoms {
                        SessionPreview(phases: plan.phases).emberCard(accentTop: true)
                    }
                    PlanPhasesCard(phases: plan.phases)
                    coachNote
                } else {
                    Text("Keep a conversational pace.").font(.subheadline).foregroundStyle(RunStyle.primaryText)
                }
            }.frame(maxWidth: .infinity, alignment: .leading).padding(20).padding(.bottom, 12)
                .background(alignment: .top) { AmbientGlow() }
        }.emberScreen()
            .navigationTitle("").navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
            .safeAreaInset(edge: .bottom) { timerButton }
            .sheet(isPresented: $workout) { WorkoutFlowView() }
    }
    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(eyebrow).font(.footnote.weight(.semibold)).foregroundStyle(RunStyle.accentText)
            Text(scheduled ? WorkoutKind.displayName(plan.title) : "Rest day")
                .font(.largeTitle.bold()).foregroundStyle(RunStyle.primaryText).accessibilityAddTraits(.isHeader)
            if scheduled {
                Text(durationSubtitle).font(.subheadline).foregroundStyle(RunStyle.secondaryText)
            } else {
                Text(date > .now && !today ? "No workout planned" : "No scheduled workout today.")
                    .font(.subheadline).foregroundStyle(RunStyle.secondaryText)
            }
        }
    }
    private var eyebrow: String {
        let day = date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())
        return day + (today ? " · Today" : scheduled && date > .now ? " · Preview" : "")
    }
    private var durationSubtitle: AttributedString {
        var duration = AttributedString("\(plan.minutes) min")
        duration.foregroundColor = RunStyle.primaryText
        duration.font = .subheadline.weight(.semibold)
        duration.append(AttributedString(today ? " · planned for today" : " · may change after your next workout"))
        return duration
    }
    @ViewBuilder private var coachNote: some View {
        if plan.adjustment == .symptoms {
            VStack(alignment: .leading, spacing: 16) {
                Label("Check-in warning", systemImage: "exclamationmark.shield")
                    .font(RunType.title).foregroundStyle(RunStyle.primaryText)
                Text(plan.reason).font(.subheadline).foregroundStyle(RunStyle.secondaryText)
            }.emberCard()
        } else {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "bubble.left").foregroundStyle(RunStyle.warmUpText).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 8) {
                    SessionCoachingNote(coaching: SessionCoaching(plan, state: store.state, at: today ? .now : date))
                    if !plan.isInterval {
                        Text("Keep a conversational pace.").foregroundStyle(RunStyle.primaryText)
                    }
                }
            }.font(.subheadline)
        }
    }
    private var timerButton: some View {
        Button { workout = true } label: {
            Label(today ? "Open workout timer" : "Open today’s workout", systemImage: "play.fill")
        }.buttonStyle(PrimaryButtonStyle()).padding(20)
            .background { CanvasBarBackground() }
    }
}

private struct PlanPhasesCard: View {
    let phases: [WorkoutPhase]
    private var groups: [PlanPhaseGroup] { PlanPhasePresentation.groups(phases) }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(groups) { group in
                phaseGroup(group)
                if group.id != groups.last?.id { Rectangle().fill(RunStyle.border).frame(height: 0.5) }
            }
        }.padding(.horizontal, 18).padding(.vertical, 4)
            .background(RunStyle.surface, in: RoundedRectangle(cornerRadius: 22))
            .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(RunStyle.border, lineWidth: 1))
    }
    private func phaseGroup(_ group: PlanPhaseGroup) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if group.isPair && (group.rounds > 1 || group.isEffortPair) {
                Text("\(group.rounds) \(group.rounds == 1 ? "round" : "rounds")").font(.footnote.weight(.semibold))
                    .foregroundStyle(RunStyle.secondaryText).padding(.top, 14).padding(.bottom, 2)
            }
            if group.isPair {
                ForEach(Array(group.phases.prefix(2))) { phaseRow($0) }
            } else {
                ForEach(group.phases) { phaseRow($0) }
            }
        }
    }
    private func phaseRow(_ phase: WorkoutPhase) -> some View {
        HStack(spacing: 14) {
            Circle().fill(RunStyle.phase(phase.resolvedKind)).frame(width: 10, height: 10)
                .background(Circle().fill(RunStyle.phase(phase.resolvedKind).opacity(0.20)).padding(-5))
                .accessibilityHidden(true)
            Text(phase.title).font(.body).foregroundStyle(RunStyle.primaryText)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(WorkoutRecord.clock(phase.seconds)).font(.body.weight(.semibold)).monospacedDigit()
                .foregroundStyle(RunStyle.primaryText).fixedSize()
        }.frame(minHeight: 52).accessibilityElement(children: .combine)
    }
}
