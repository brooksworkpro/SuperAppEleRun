import SwiftUI

private enum HomeSheet: String, Identifiable {
    case profile, workout, goal
    var id: String { rawValue }
}
private enum HomePage { case fitness, options, history, day(Date) }

/// Today: the climb behind one panel, then the week and the cardio age under it.
struct HomeView: View {
    /// The launch mark, first run or a sheet from outside this tab is in front of Today.
    var isCovered = false
    @Environment(EleRunStore.self) private var store
    @Environment(FirstRunPresentation.self) private var firstRun
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.scenePhase) private var scenePhase
    @State private var sheet: HomeSheet?
    @State private var page: HomePage?
    @State private var selectedWorkout: WorkoutRecord?
    @State private var repeatedWorkout: WorkoutRecord?
    @State private var milestone: FitnessMilestone?
    @State private var checkIn = false
    @State private var requestCheckIn = false
    @State private var reviewRecordedSymptoms = false
    @State private var showsWhy = false
    @State private var scroll = ClimbScroll()
    @State private var time = ClimbTime.at()
    @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    @State private var onScreen = false
    @State private var fill = ClimbFill.none
    /// Moves the in-progress light along while Today is open.
    @State private var now = Date.now
    @State private var panelHeight: CGFloat = 230
    @State private var headerHeight: CGFloat = 96

    private var isShowing: Bool {
        onScreen && !isCovered && scenePhase == .active && sheet == nil && page == nil && selectedWorkout == nil
            && repeatedWorkout == nil && milestone == nil && !checkIn
    }
    /// Everything is in its final state from the start.
    private var still: Bool { reduceMotion || voiceOver || lowPower }
    var body: some View {
        NavigationStack {
            GeometryReader { geometry in
                let layout = ClimbLayout(size: geometry.size, statusBar: geometry.safeAreaInsets.top,
                                         leading: geometry.safeAreaInsets.leading, panel: panelHeight, header: headerHeight)
                ScrollViewReader { reader in
                    ScrollView { content(layout, reader: reader) }
                        .background { scene(layout).ignoresSafeArea() }
                }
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
        .onAppear { onScreen = true; time = .at(); now = .now }
        .onDisappear { onScreen = false }
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)) { _ in
            lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
        .task(id: isShowing) { await keepTime() }
        .onChange(of: still) { _, settled in
            if settled { fill = .none }
        }
        .onChange(of: ClimbFill.Key(workout: store.todaysWorkout?.id, isShowing: isShowing), initial: true) { _, key in
            fill = ClimbFills.shared.next(key, still: still)
        }
    }

    // MARK: The scene

    private func scene(_ layout: ClimbLayout) -> some View {
        let panelY = (layout.panelTop + layout.statusBar + layout.lift) / max(0.01, layout.scale)
        let moving = isShowing && !still
        let interval = moving ? store.state.activeSession.flatMap(ClimbLighting.runningInterval) : nil
        return ClimbScene(time: time, age: store.cardioAge, mountain: store.mountain,
                          summitLight: store.summitLight, lighting: lighting.visible(above: panelY),
                          runningInterval: interval, goal: store.cardioGoals.map(TodayReading.goal),
                          runs: moving && store.todayCard == .planned, animateSky: moving,
                          twilight: ClimbTwilight(at: now), fill: fill,
                          filled: { ControlFeedback.reading(); fill = .none }, width: layout.width, x: layout.x,
                          lift: layout.lift, scroll: scroll)
    }

    private var lighting: ClimbLighting {
        switch store.todayCard {
        case .planned: return .planned(store.todayPlan.phases)
        case .done: return .done
        case .inProgress:
            guard let session = store.state.activeSession else { return .planned(store.todayPlan.phases) }
            // Whole percents, so the light isn't redrawn for every second.
            let progress = session.elapsed(at: max(now, session.startedAt)) / max(1, session.totalSeconds)
            var light = ClimbLighting.inProgress(session.phases, progress: (progress * 100).rounded() / 100)
            light.marker = progress * light.finish
            return light
        case .rest, .checkDue, .safetyHold: return .unlit
        }
    }

    /// The sky and a running workout's light, kept up to date only while Today is open.
    private func keepTime() async {
        guard isShowing else { return }
        time = .at()
        now = .now
        while !Task.isCancelled {
            let running = store.state.activeSession?.isPaused == false
            let change = min(ClimbTime.nextChange(after: now), ClimbTwilight.nextUpdate(after: now))
            let wait = min(running ? 10 : .infinity, max(1, change.timeIntervalSinceNow + 0.5))
            try? await Task.sleep(for: .seconds(wait))
            guard !Task.isCancelled else { return }
            time = .at()
            now = .now
        }
    }

    // MARK: The page

    private func content(_ layout: ClimbLayout, reader: ScrollViewProxy) -> some View {
        let week = store.todayWeek
        let header = TodayTop.Header(age: store.cardioAge, isProfileEstimate: store.isProfileEstimate,
                                     comparison: store.cardioComparison, goalText: store.cardioGoals.map(TodayReading.goal),
                                     milestone: store.state.isDemo ? nil : store.state.fitnessJourney?.pending,
                                     sessions: week.sessions, date: store.currentDate)
        return VStack(spacing: Space.x12) {
            VStack(spacing: 0) {
                TodayTop(header: header, layout: layout, corner: store.todayCorner, scroll: scroll,
                         showWeek: { withAnimation(reduceMotion ? nil : .smooth) { reader.scrollTo("week", anchor: .top) } },
                         open: open, headerHeight: $headerHeight)
                TodayPanel(card: store.todayCard, isShowing: isShowing, showsWhy: $showsWhy, open: open)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                        // Opening "Why this session" grows the page down; the panel's top stays.
                        if !showsWhy { panelHeight = height }
                    }
                    .padding(.horizontal, Space.x12)
                    .overlay(alignment: .bottom) {
                        Color.clear.frame(height: 1).alignmentGuide(.bottom) { $0[.bottom] - ClimbLayout.gap }.id("panelEnd")
                    }
            }
            VStack(spacing: Space.x12) {
                WeekActivityCard(week: week, units: store.preferences.units, open: open).id("week")
                CardioAgeCard(open: open)
                underTheCards
            }.padding(.horizontal, Space.x12).modifier(ClimbCardsFade(scroll: scroll))
        }
        .padding(.bottom, Space.x24)
        .onGeometryChange(for: CGFloat.self) { -$0.frame(in: .scrollView).minY } action: { scroll.moved(to: $0) }
        .onChange(of: store.todayCard) { _, _ in showsWhy = false }
        .onChange(of: showsWhy) { _, opened in
            // Just far enough that the lines that opened clear the tab bar.
            if opened { withAnimation(reduceMotion ? nil : .snappy) { reader.scrollTo("panelEnd", anchor: .bottom) } }
        }
    }

    private var underTheCards: some View {
        VStack(spacing: Space.x4) {
            Button { page = .history } label: {
                Text("Workouts").frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
            }.font(RunType.subheadline).foregroundStyle(RunStyle.primaryText).buttonStyle(.plain)
                .accessibilityIdentifier("today.allWorkouts")
            ExportReminderRow().padding(.horizontal, Space.x20)
        }
    }

    private func open(_ destination: TodayDestination) {
        switch destination {
        case .workout: sheet = .workout
        case .profile: sheet = .profile
        case .goal: sheet = .goal
        case .fitness: page = .fitness
        case .options: page = .options
        case .history: page = .history
        case .day(let date): page = .day(date)
        case .about: firstRun.present(.about, store: store)
        case .checkIn: requestCheckIn = true
        case .symptoms: reviewRecordedSymptoms = true
        case .milestone(let pending): milestone = pending
        case .summary(let workout): selectedWorkout = workout
        case .again(let workout): repeatedWorkout = workout
        }
    }

    @ViewBuilder private func sheetContent(_ destination: HomeSheet) -> some View {
        switch destination {
        case .profile: ProfileEditor(startFresh: store.state.isDemo)
        case .workout: WorkoutFlowView()
        case .goal: CardioGoalSheet()
        }
    }
    @ViewBuilder private func pageContent(_ destination: HomePage) -> some View {
        switch destination {
        case .fitness: FitnessView()
        case .options: WorkoutSettingsView()
        case .history: SavedWorkoutsView()
        case .day(let date):
            let scheduled = !store.preferences.planPaused && store.runDays.contains(Calendar.current.component(.weekday, from: date))
            PlanDayView(date: date, scheduled: scheduled)
        }
    }
}
