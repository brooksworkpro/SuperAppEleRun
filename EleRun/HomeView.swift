import SwiftUI

private enum HomeSheet: String, Identifiable {
    case profile, workout
    var id: String { rawValue }
}
private enum HomePage { case fitness, options, history }

struct HomeView: View {
    @Environment(EleRunStore.self) private var store
    @Environment(FirstRunPresentation.self) private var firstRun
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var sheet: HomeSheet?
    @State private var page: HomePage?
    @State private var selectedWorkout: WorkoutRecord?
    @State private var repeatedWorkout: WorkoutRecord?
    @State private var milestone: FitnessMilestone?
    @State private var checkIn = false
    @State private var requestCheckIn = false
    @State private var reviewRecordedSymptoms = false
    @State private var showsWhy = false

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        let time = hour < 12 ? "Good morning" : hour < 17 ? "Good afternoon" : "Good evening"
        return store.displayName.isEmpty ? time : "\(time), \(store.displayName)"
    }
    private var todaysWorkout: WorkoutRecord? {
        store.workouts.first { Calendar.current.isDateInToday($0.date) }
    }
    private var restDay: Bool {
        store.preferences.planPaused || !store.runDays.contains(Calendar.current.component(.weekday, from: .now))
    }
    private var plannedMinutes: Double? {
        guard !store.safetyHold else { return nil }
        if store.state.activeSession != nil { return Double(store.todayPlan.minutes) }
        return todaysWorkout == nil && !restDay ? Double(store.todayPlan.minutes) : nil
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                dashboard.padding(.horizontal, Space.x20).padding(.bottom, Space.x32)
                    .background(alignment: .top) { AmbientGlow() }
            }.emberScreen().toolbar(.hidden, for: .navigationBar)
                .sheet(item: $sheet) { sheetContent($0) }
                .navigationPage(item: $page) { pageContent($0) }
                .navigationPage(item: $milestone) { CardioAgeReveal(milestone: $0) }
                .sheet(item: $selectedWorkout) {
                    WorkoutSummarySheet(workoutID: $0.id)
                }
                .sheet(item: $repeatedWorkout) { WorkoutFlowView(repeating: $0) }
                .sheet(isPresented: $checkIn) { CheckInEditor() }
                .modifier(CheckInPrompt(presented: $checkIn, requested: $requestCheckIn))
                .alert("Review recorded symptoms", isPresented: $reviewRecordedSymptoms) {
                    Button("Symptoms have resolved") { store.resolveRecordedSymptoms() }
                    Button("Keep workouts paused", role: .cancel) { }
                } message: {
                    Text("Keep workouts paused until the symptoms you recorded have resolved. Seek medical advice before resuming.")
                }
        }
    }

    private var dashboard: some View {
        VStack(alignment: .leading, spacing: Space.x24) {
            VStack(alignment: .leading, spacing: Space.x12) {
                header
                CardioAgeDial(width: dialWidth, offersSetup: !offersSetup,
                              action: { page = .fitness }, profileAction: { sheet = .profile },
                              milestoneAction: { milestone = $0 })
            }
            todayCard
            WeekActivityCard(plannedMinutes: plannedMinutes)
            underTheWeek
        }
    }
    /// Small enough for Start to fit above the tab bar; full size when the text inside needs it.
    private var dialWidth: CGFloat {
        typeSize.isAccessibilitySize || store.cardioAge == nil ? .infinity : 296
    }
    /// A real profile that isn't finished; sample data has its own banner.
    private var offersSetup: Bool { !store.state.isDemo && store.needsProfileSetup }

    private var header: some View {
        VStack(alignment: .leading, spacing: Space.x8) {
            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.x8))
                : AnyLayout(HStackLayout(alignment: .center, spacing: Space.x8))
            layout {
                Text(Date().formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
                    .font(.footnote.weight(.semibold)).foregroundStyle(RunStyle.secondaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if store.currentCheckIn == nil {
                    Button { requestCheckIn = true } label: {
                        Chip(title: "Weekly check-in", symbol: "checklist").minimumTapTarget()
                    }.buttonStyle(.plain).accessibilityIdentifier("today.weeklyCheckIn")
                }
            }
            Text(greeting).font(RunType.title).foregroundStyle(RunStyle.primaryText)
            if store.state.isDemo {
                DemoBanner { firstRun.present(.about, store: store) }
            } else if offersSetup {
                setupRow
            }
        }.padding(.top, Space.x4)
    }

    private var setupRow: some View {
        Button { sheet = .profile } label: {
            HStack(spacing: Space.x8) {
                Image(systemName: "person").accessibilityHidden(true)
                Text("Set up profile")
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").accessibilityHidden(true)
            }.font(RunType.caption).foregroundStyle(RunStyle.primaryText)
                .padding(.horizontal, Space.x16).padding(.vertical, Space.x12)
                .background(RunStyle.elevated, in: Capsule()).minimumTapTarget()
        }.buttonStyle(.plain).accessibilityIdentifier("today.setUpProfile")
    }

    @ViewBuilder private var todayCard: some View {
        if store.safetyHold { safetyCard }
        else if store.state.activeSession != nil { sessionCard }
        else if let workout = todaysWorkout { completedCard(workout) }
        else if restDay { restCard }
        else if let due = store.leadingCheck { checkCard(due: due) }
        else { sessionCard }
    }

    private var sessionCard: some View {
        let plan = store.todayPlan
        let why = TodayReading.why(plan, state: store.state, outlook: store.cardioOutlook)
        return VStack(alignment: .leading, spacing: Space.x16) {
            sessionLabel
            sessionHeading
            IntervalBar(phases: plan.phases, height: 28)
            Text(TodayPhaseSummary.coloredText(plan.phases)).font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            if why.showsCardio { cardioLine(why) }
            if why.showsReason { reasonLine(why) }
            Button(store.state.activeSession == nil ? "Start" : "Resume workout") { sheet = .workout }
                .buttonStyle(PrimaryButtonStyle()).accessibilityIdentifier("today.start")
            sessionLinks(why)
            if showsWhy, why.hasMore {
                if !why.showsCardio { cardioLine(why) }
                if !why.showsReason { reasonLine(why) }
            }
        }.emberCard(accentTop: true).accessibilityElement(children: .contain).accessibilityIdentifier("today.session")
    }
    private func cardioLine(_ why: TodayReading.Why) -> some View {
        Label(why.cardio, systemImage: "heart")
            .font(RunType.footnote).foregroundStyle(RunStyle.primaryText)
            .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("today.phase")
    }
    private func reasonLine(_ why: TodayReading.Why) -> some View {
        Label(why.reason, systemImage: "bubble.left")
            .font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
            .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("today.reason")
    }
    private func sessionLinks(_ why: TodayReading.Why) -> some View {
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
                        Image(systemName: showsWhy ? "chevron.up" : "chevron.down").font(RunType.caption)
                            .accessibilityHidden(true)
                    }.stackedTapTarget(typeSize.isAccessibilitySize)
                }.accessibilityValue(showsWhy ? "Open" : "Closed").accessibilityIdentifier("today.why")
            }
            if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
            Button { page = .options } label: { Text("Options").stackedTapTarget(typeSize.isAccessibilitySize) }
                .accessibilityIdentifier("today.options")
        }.font(RunType.subheadline).foregroundStyle(RunStyle.primaryText).buttonStyle(.plain)
    }

    private func checkCard(due: Date) -> some View {
        VStack(alignment: .leading, spacing: Space.x16) {
            Text("Fitness check due").font(.footnote.weight(.semibold)).foregroundStyle(RunStyle.accentText)
            Text(FieldTestKind.recommended(profileEstimate: store.profileVO2Estimate).title).font(RunType.title)
            Text("This updates your cardio age. If the number goes up, that's information, not a failure.")
                .font(RunType.subheadline).foregroundStyle(RunStyle.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            Button("Start the check") { page = .fitness }.buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("today.startCheck")
            Button { store.checkSkips.skip(due: due) } label: {
                Text("Do today's session instead").minimumTapTarget()
            }.font(RunType.subheadline).foregroundStyle(RunStyle.primaryText).buttonStyle(.plain)
                .accessibilityIdentifier("today.sessionInstead")
        }.emberCard(accentTop: true).accessibilityElement(children: .contain).accessibilityIdentifier("today.checkDue")
    }

    private var sessionLabel: some View {
        Text("Today's session").font(.footnote.weight(.semibold)).foregroundStyle(RunStyle.accentText)
    }
    private var sessionHeading: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.x8))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Space.x12))
        return layout {
            Text(store.todaysKind.rawValue).font(RunType.title).frame(maxWidth: .infinity, alignment: .leading)
            NumberWithUnit(value: "\(store.todayPlan.minutes)", unit: "min")
        }
    }

    private var safetyCard: some View {
        VStack(alignment: .leading, spacing: Space.x16) {
            sessionLabel
            Label("Check-in warning", systemImage: "exclamationmark.shield").font(RunType.title)
            Text("Your check-in includes warning symptoms. Hold off on exercise and seek medical advice.")
                .font(RunType.subheadline).foregroundStyle(RunStyle.secondaryText)
            Button("Review recorded symptoms") { reviewRecordedSymptoms = true }.buttonStyle(PrimaryButtonStyle())
        }.emberCard().accessibilityElement(children: .contain).accessibilityIdentifier("today.safetyHold")
    }

    private func completedCard(_ workout: WorkoutRecord) -> some View {
        VStack(alignment: .leading, spacing: Space.x16) {
            Label(store.state.isDemo ? "Sample journey" : "Done today", systemImage: "checkmark.circle.fill")
                .font(RunType.footnote).foregroundStyle(RunStyle.positiveText)
            Text(WorkoutKind.displayName(workout.title)).font(RunType.title)
            Text("\(TodayWorkoutReading.distance(workout.completedDistanceKM, units: store.preferences.units)) · \(WorkoutRecord.clock(workout.seconds))")
                .font(RunType.subheadline).foregroundStyle(RunStyle.secondaryText)
            if let outcome = TodayReading.outcome(workout, state: store.state, cardio: store.cardioStatus) {
                Text(outcome).font(RunType.subheadline).foregroundStyle(RunStyle.primaryText)
                    .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("today.outcome")
            }
            Button("Go again") { repeatedWorkout = workout }.buttonStyle(SecondaryButtonStyle())
                .accessibilityIdentifier("today.goAgain")
            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
                : AnyLayout(HStackLayout(spacing: Space.x16))
            layout {
                Button { selectedWorkout = workout } label: { Text("View workout").stackedTapTarget(typeSize.isAccessibilitySize) }
                if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
                Button { sheet = .workout } label: { Text("Start a different workout").stackedTapTarget(typeSize.isAccessibilitySize) }
            }.font(RunType.footnote).foregroundStyle(RunStyle.primaryText).buttonStyle(.plain)
        }.emberCard().accessibilityElement(children: .contain).accessibilityIdentifier("today.completed")
    }

    private var restCard: some View {
        VStack(alignment: .leading, spacing: Space.x16) {
            Label("Rest day", systemImage: "leaf").font(RunType.title)
            VStack(alignment: .leading, spacing: Space.x4) {
                if store.preferences.planPaused { Text("Plan is paused.") }
                Text("No workout planned today.")
            }.font(RunType.subheadline).foregroundStyle(RunStyle.secondaryText)
            Button("Start an extra workout") { sheet = .workout }.buttonStyle(SecondaryButtonStyle())
            Button { sheet = .profile } label: { Text("Adjust my schedule").minimumTapTarget() }
                .font(RunType.subheadline).foregroundStyle(RunStyle.primaryText).buttonStyle(.plain)
        }.emberCard().accessibilityElement(children: .contain).accessibilityIdentifier("today.restDay")
    }

    private var underTheWeek: some View {
        VStack(spacing: Space.x4) {
            Button { page = .history } label: {
                Text("Workouts").frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
            }.font(RunType.subheadline).foregroundStyle(RunStyle.primaryText).buttonStyle(.plain)
                .accessibilityIdentifier("today.allWorkouts")
            ExportReminderRow()
        }
    }

    @ViewBuilder private func sheetContent(_ destination: HomeSheet) -> some View {
        switch destination {
        case .profile: ProfileEditor(startFresh: store.state.isDemo)
        case .workout: WorkoutFlowView()
        }
    }
    @ViewBuilder private func pageContent(_ destination: HomePage) -> some View {
        switch destination {
        case .fitness: FitnessView()
        case .options: WorkoutSettingsView()
        case .history: SavedWorkoutsView()
        }
    }
}
