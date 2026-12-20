import SwiftUI

/// What Today leads with, most important first.
enum TodayCard: Equatable {
    case safetyHold, inProgress, rest, planned
    case done(WorkoutRecord)
    case checkDue(Date)
}

extension EleRunStore {
    var todaysWorkout: WorkoutRecord? { workouts.first { Calendar.current.isDateInToday($0.date) } }
    var todayCard: TodayCard {
        if safetyHold { return .safetyHold }
        if state.activeSession != nil { return .inProgress }
        if let workout = todaysWorkout { return .done(workout) }
        if preferences.planPaused || !runDays.contains(Calendar.current.component(.weekday, from: .now)) { return .rest }
        if let due = leadingCheck { return .checkDue(due) }
        return .planned
    }
}

/// The one panel over the scene: today's session, or what stands in its place.
struct TodayPanel: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let card: TodayCard
    let isShowing: Bool
    @Binding var showsWhy: Bool
    let open: (TodayDestination) -> Void

    var body: some View {
        switch card {
        case .safetyHold: safetyHold
        case .inProgress, .planned: session
        case .done(let workout): done(workout)
        case .rest: restDay
        case .checkDue(let due): checkDue(due)
        }
    }

    // MARK: Planned or in progress

    private var session: some View {
        let plan = store.todayPlan
        let why = TodayReading.why(plan, state: store.state, outlook: store.cardioOutlook)
        return VStack(alignment: .leading, spacing: Space.x12) {
            if let active = store.state.activeSession {
                TimelineView(.animation(minimumInterval: 1, paused: !isShowing || active.isPaused)) { tick in
                    activeHeader(active, at: tick.date)
                }
            } else {
                sides {
                    ClimbTitle(WorkoutKind.displayName(plan.title))
                } trailing: {
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        ClimbTitle("\(plan.minutes)")
                        Text("min").font(RunType.subheadline).foregroundStyle(RunStyle.climbText)
                    }.accessibilityElement(children: .combine)
                }
                SessionProfile(timeline: SessionTimeline(plan.phases)).frame(height: 32)
                Text(TodayPhaseSummary.coloredText(plan.phases, onGlass: true))
                    .font(RunType.footnote).foregroundStyle(RunStyle.climbText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if why.showsCardio { cardioLine(why) }
            if why.showsReason { reasonLine(why) }
            Button { open(.workout) } label: {
                if store.state.activeSession != nil {
                    Label("Return to workout", systemImage: "timer")
                } else {
                    Label("Start", systemImage: "play.fill")
                }
            }.buttonStyle(ClimbButtonStyle()).accessibilityIdentifier("today.start")
            links(why)
            if showsWhy, why.hasMore {
                if !why.showsCardio { cardioLine(why) }
                if !why.showsReason { reasonLine(why) }
            }
        }.climbPanel().accessibilityElement(children: .contain).accessibilityIdentifier("today.session")
    }
    private func activeHeader(_ session: ActiveSession, at date: Date) -> some View {
        let elapsed = session.elapsed(at: date)
        let (phase, into) = session.phase(at: date)
        let finished = elapsed >= session.totalSeconds
        let state = finished ? "Complete" : session.isPaused
            ? (session.autoPaused == true ? "Auto-paused" : "Paused") : "In progress"
        let remaining = WorkoutRecord.clock(ceil(max(0, phase.seconds - into)))
        return VStack(alignment: .leading, spacing: Space.x8) {
            Text("\(state) · \(WorkoutKind.displayName(session.plan?.title ?? session.kind.rawValue))")
                .font(RunType.footnote).foregroundStyle(RunStyle.climbText)
            sides {
                ClimbTitle(finished ? "Ready to save" : phase.title)
            } trailing: {
                ClimbTitle(finished ? WorkoutRecord.clock(elapsed) : remaining)
                    .accessibilityLabel(finished ? "Active time \(WorkoutRecord.clock(elapsed))" : "\(remaining) left in this phase")
            }
            SessionProfile(timeline: SessionTimeline(session.phases), elapsed: elapsed).frame(height: 42)
            Text("\(WorkoutRecord.clock(elapsed)) of \(WorkoutRecord.clock(session.totalSeconds))")
                .font(RunType.footnote).foregroundStyle(RunStyle.climbText)
        }.accessibilityElement(children: .combine)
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
                    Text("Why this session").stackedTapTarget(typeSize.isAccessibilitySize)
                }.accessibilityValue(showsWhy ? "Open" : "Closed").accessibilityIdentifier("today.why")
            }
            if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
            Button { open(.options) } label: { Text("Options").stackedTapTarget(typeSize.isAccessibilitySize) }
                .accessibilityIdentifier("today.options")
        }.font(RunType.subheadline).foregroundStyle(RunStyle.primaryText).buttonStyle(.plain)
            .padding(.top, typeSize.isAccessibilitySize ? 0 : Space.x4)
    }

    // MARK: In its place

    private func checkDue(_ due: Date) -> some View {
        VStack(alignment: .leading, spacing: Space.x12) {
            VStack(alignment: .leading, spacing: Space.x4) {
                Text("Fitness check due").font(.footnote.weight(.semibold)).foregroundStyle(RunStyle.onGlass(RunStyle.accentText))
                ClimbTitle(FieldTestKind.recommended(profileEstimate: store.profileVO2Estimate).title)
            }
            Text("This updates your cardio age. If the number goes up, that's information, not a failure.")
                .font(RunType.subheadline).foregroundStyle(RunStyle.climbText)
                .fixedSize(horizontal: false, vertical: true)
            Button("Start the check") { open(.fitness) }.buttonStyle(ClimbButtonStyle())
                .accessibilityIdentifier("today.startCheck")
            centered("Do today's session instead") { store.checkSkips.skip(due: due) }
                .accessibilityIdentifier("today.sessionInstead")
        }.climbPanel().accessibilityElement(children: .contain).accessibilityIdentifier("today.checkDue")
    }

    private var safetyHold: some View {
        VStack(alignment: .leading, spacing: Space.x16) {
            Label("Check-in warning", systemImage: "exclamationmark.shield").font(RunType.title)
            Text("Your check-in includes warning symptoms. Hold off on exercise and seek medical advice.")
                .font(RunType.subheadline).foregroundStyle(RunStyle.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            Button("Review recorded symptoms") { open(.symptoms) }.buttonStyle(ClimbButtonStyle())
        }.climbPanel(solid: true).accessibilityElement(children: .contain).accessibilityIdentifier("today.safetyHold")
    }

    private func done(_ workout: WorkoutRecord) -> some View {
        VStack(alignment: .leading, spacing: Space.x12) {
            VStack(alignment: .leading, spacing: Space.x4) {
                sides {
                    ClimbTitle(WorkoutKind.displayName(workout.title))
                } trailing: {
                    if store.state.isDemo {
                        Text("Sample journey").font(.subheadline.weight(.semibold)).foregroundStyle(RunStyle.onGlass(RunStyle.positiveText))
                    } else {
                        ClimbTitle("Done", color: RunStyle.positiveText)
                    }
                }
                HStack(spacing: Space.x12) {
                    if (workout.capture?.routePointCount ?? 0) > 1 {
                        TodayRouteThumbnail(workout: workout, size: 56)
                    }
                    VStack(alignment: .leading, spacing: Space.x4) {
                        Text("\(TodayWorkoutReading.distance(workout.completedDistanceKM, units: store.preferences.units)) · \(WorkoutRecord.clock(workout.seconds))")
                        if workout.pace(units: store.preferences.units) != "—" {
                            Text("Avg pace · \(workout.pace(units: store.preferences.units))").font(RunType.footnote)
                        }
                    }
                }.font(RunType.subheadline).foregroundStyle(RunStyle.climbText)
            }
            if let outcome = TodayReading.outcome(workout, state: store.state, cardio: store.cardioStatus) {
                Text(outcome).font(RunType.subheadline).foregroundStyle(RunStyle.primaryText)
                    .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("today.outcome")
            }
            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: Space.x8)) : AnyLayout(HStackLayout(spacing: Space.x12))
            layout {
                Button("View workout") { open(.summary(workout)) }
                Button("Go again") { open(.again(workout)) }.accessibilityIdentifier("today.goAgain")
            }.buttonStyle(ClimbQuietButtonStyle())
            centered("Start a different workout") { open(.workout) }
        }.climbPanel().accessibilityElement(children: .contain).accessibilityIdentifier("today.completed")
    }

    private var restDay: some View {
        VStack(alignment: .leading, spacing: Space.x16) {
            VStack(alignment: .leading, spacing: Space.x4) {
                ClimbTitle("Rest day")
                if let day = store.nextSession {
                    Button { open(.day(day.date)) } label: {
                        HStack(spacing: Space.x8) {
                            VStack(alignment: .leading, spacing: Space.x4) {
                                Text("Up next · \(day.date.formatted(.dateTime.weekday(.wide)))")
                                    .font(RunType.footnote).foregroundStyle(RunStyle.climbText)
                                Text("\(day.name) · \(day.minutes) min").font(RunType.headline)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.forward").font(.footnote.bold())
                        }.padding(.vertical, Space.x8).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityHint("Preview this session")
                } else {
                    Text(store.preferences.planPaused ? "Plan is paused." : TodayReading.next(nil))
                        .font(RunType.subheadline).foregroundStyle(RunStyle.climbText)
                }
            }
            Button("Start an extra workout") { open(.workout) }.buttonStyle(ClimbQuietButtonStyle())
            centered("Adjust my schedule") { open(.profile) }
        }.climbPanel().accessibilityElement(children: .contain).accessibilityIdentifier("today.restDay")
    }

    // MARK: Shared

    private func centered(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(title).multilineTextAlignment(.center).minimumTapTarget() }
            .font(RunType.subheadline).foregroundStyle(RunStyle.primaryText).buttonStyle(.plain)
            .frame(maxWidth: .infinity).padding(.top, Space.x4)
    }
    private func sides(@ViewBuilder leading: () -> some View, @ViewBuilder trailing: () -> some View) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.x4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Space.x12))
        return layout {
            leading().frame(maxWidth: .infinity, alignment: .leading)
            trailing()
        }
    }
}
