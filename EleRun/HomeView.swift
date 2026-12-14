import SwiftUI

private enum HomeSheet: String, Identifiable {
    case profile, workout
    var id: String { rawValue }
}
private enum HomePage { case fitness, science, options, history }

struct HomeView: View {
    @Environment(EleRunStore.self) private var store
    @Environment(FirstRunPresentation.self) private var firstRun
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var sheet: HomeSheet?
    @State private var page: HomePage?
    @State private var selectedWorkout: WorkoutRecord?
    @State private var repeatedWorkout: WorkoutRecord?
    @State private var milestone: FitnessMilestone?
    @State private var checkIn = false
    @State private var requestCheckIn = false
    @State private var reviewRecordedSymptoms = false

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
        VStack(alignment: .leading, spacing: Space.x16) {
            header
            CardioAgeCard(action: { page = .fitness }, profileAction: { sheet = .profile },
                          milestoneAction: { milestone = $0 })
            todayCard
            WeekActivityCard(plannedMinutes: plannedMinutes)
            lastWorkout
            ExportReminderCard()
            profilePrompt
        }
    }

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
        }.padding(.top, Space.x12)
    }

    @ViewBuilder private var todayCard: some View {
        if store.safetyHold { safetyCard }
        else if store.state.activeSession != nil { sessionCard }
        else if let workout = todaysWorkout { completedCard(workout) }
        else if restDay { restCard }
        else { sessionCard }
    }

    private var sessionCard: some View {
        let plan = store.todayPlan
        let reason = plan.reason.trimmingCharacters(in: .whitespacesAndNewlines)
        return VStack(alignment: .leading, spacing: Space.x16) {
            sessionLabel
            sessionHeading
            IntervalBar(phases: plan.phases, height: 28)
            Text(TodayPhaseSummary.coloredText(plan.phases)).font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            Label(store.cardioOutlook.line(for: plan), systemImage: "heart")
                .font(RunType.footnote).foregroundStyle(RunStyle.primaryText)
                .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("today.phase")
            Label(reason.isEmpty ? "Keep every jog easy enough to talk." : reason, systemImage: "bubble.left")
                .font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            Button(store.state.activeSession == nil ? "Start" : "Resume workout") { sheet = .workout }
                .buttonStyle(PrimaryButtonStyle()).accessibilityIdentifier("today.start")
            sessionOptions
        }.emberCard(accentTop: true).accessibilityIdentifier("today.session")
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
    private var sessionOptions: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Space.x8) { optionControls }
            VStack(alignment: .leading, spacing: Space.x8) { optionControls }
        }
    }
    @ViewBuilder private var optionControls: some View {
        Button { page = .options } label: {
            Chip(title: store.workoutOptions.mode == .outdoor ? "Outdoor" : "Indoor",
                 symbol: store.workoutOptions.mode == .outdoor ? "location" : "house").minimumTapTarget()
        }.buttonStyle(.plain).accessibilityLabel("Recording options")
        Button { page = .options } label: {
            Chip(title: "Voice · \(store.workoutOptions.selectedCoach.name)", symbol: "speaker.wave.2").minimumTapTarget()
        }.buttonStyle(.plain).accessibilityLabel("Voice and coach options")
        GlassCircleButton(symbol: "info", accessibilityLabel: "About this workout") { page = .science }
    }

    private var safetyCard: some View {
        VStack(alignment: .leading, spacing: Space.x16) {
            sessionLabel
            Label("Check-in warning", systemImage: "exclamationmark.shield").font(RunType.title)
            Text("Your check-in includes warning symptoms. Hold off on exercise and seek medical advice.")
                .font(RunType.subheadline).foregroundStyle(RunStyle.secondaryText)
            Button("Review recorded symptoms") { reviewRecordedSymptoms = true }.buttonStyle(PrimaryButtonStyle())
        }.emberCard().accessibilityIdentifier("today.safetyHold")
    }

    private func completedCard(_ workout: WorkoutRecord) -> some View {
        VStack(alignment: .leading, spacing: Space.x16) {
            sessionLabel
            Label(store.state.isDemo ? "Sample journey" : "Done today", systemImage: "checkmark.circle.fill")
                .font(RunType.footnote).foregroundStyle(RunStyle.positiveText)
            Text(WorkoutKind.displayName(workout.title)).font(RunType.title)
            Text("\(TodayWorkoutReading.distance(workout.completedDistanceKM, units: store.preferences.units)) · \(WorkoutRecord.clock(workout.seconds))")
                .font(RunType.subheadline).foregroundStyle(RunStyle.secondaryText)
            Button("Go again") { repeatedWorkout = workout }.buttonStyle(SecondaryButtonStyle())
                .accessibilityIdentifier("today.goAgain")
            HStack(spacing: Space.x16) {
                Button { sheet = .workout } label: { Text("Start a different workout").minimumTapTarget() }
                Spacer(minLength: 0)
                Button { selectedWorkout = workout } label: { Text("View workout").minimumTapTarget() }
            }.font(RunType.footnote).foregroundStyle(RunStyle.primaryText).frame(minHeight: 44)
        }.emberCard().accessibilityIdentifier("today.completed")
    }

    private var restCard: some View {
        VStack(alignment: .leading, spacing: Space.x16) {
            sessionLabel
            Label("Rest day", systemImage: "leaf").font(RunType.title)
            if store.preferences.planPaused {
                Text("Plan is paused.").font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
            }
            Text("No workout planned today. Extra workouts are optional.")
                .font(RunType.subheadline).foregroundStyle(RunStyle.secondaryText)
            Button("Start an extra workout") { sheet = .workout }.buttonStyle(SecondaryButtonStyle())
            Button { sheet = .profile } label: { Text("Adjust my schedule").minimumTapTarget() }
                .font(RunType.subheadline).foregroundStyle(RunStyle.primaryText).frame(minHeight: 44)
        }.emberCard().accessibilityIdentifier("today.restDay")
    }

    private var lastWorkout: some View {
        VStack(spacing: Space.x8) {
            if let workout = store.workouts.first,
                store.safetyHold || store.state.activeSession != nil || workout.id != todaysWorkout?.id {
                Button { selectedWorkout = workout } label: {
                    TodayWorkoutRow(workout: workout, units: store.preferences.units)
                }.buttonStyle(.plain).accessibilityIdentifier("today.lastWorkout")
            }
            Button { page = .history } label: {
                Text("See all workouts").frame(maxWidth: .infinity).minimumTapTarget()
            }
                .font(RunType.subheadline).foregroundStyle(RunStyle.primaryText)
                .frame(maxWidth: .infinity, minHeight: 44).accessibilityIdentifier("today.allWorkouts")
        }
    }

    @ViewBuilder private var profilePrompt: some View {
        if store.state.isDemo { DemoBanner { firstRun.present(.about, store: store) } }
        else if store.needsProfileSetup {
            Button("Set up profile") { sheet = .profile }.buttonStyle(SecondaryButtonStyle())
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
        case .science: ScienceView()
        case .options: WorkoutSettingsView()
        case .history: SavedWorkoutsView()
        }
    }
}
