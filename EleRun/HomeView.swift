import SwiftUI

private enum HomeSheet: String, Identifiable {
    case profile, fitness, workout, science
    var id: String { rawValue }
}

struct HomeView: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @State private var sheet: HomeSheet?
    @State private var selectedWorkout: WorkoutRecord?
    @State private var repeatedWorkout: WorkoutRecord?
    @State private var checkIn = false
    @State private var requestCheckIn = false
    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        let time = hour < 12 ? "Morning" : hour < 17 ? "Afternoon" : "Evening"
        return "\(time), \(store.displayName.isEmpty ? "runner" : store.displayName)"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    PageHeader(title: greeting, subtitle: todaySubtitle) { requestCheckIn = true }
                    HomeBackupCard()
                    if store.state.isDemo { DemoBanner { sheet = .profile } }
                    else if store.needsProfileSetup {
                        Button("Complete your profile · enter your name & basic info") { sheet = .profile }
                            .font(.subheadline.weight(.semibold)).runCard()
                    }
                    CardioAgeCard { sheet = .fitness }
                    CardioTrendLabel()
                    FitnessProgressCard()
                    TodayRecoveryCard()
                    WeekActivityCard()
                    todayCard
                    weeklyButton
                }.padding(.horizontal, 20).padding(.bottom, 28)
            }.background(RunStyle.canvas(scheme))
                .toolbar(.hidden, for: .navigationBar)
                .sheet(item: $sheet) { sheetContent($0) }
                .sheet(item: $selectedWorkout) { WorkoutEditor(record: $0, units: store.preferences.units) }
                .sheet(item: $repeatedWorkout) { WorkoutFlowView(repeating: $0) }
                .sheet(isPresented: $checkIn) { CheckInEditor() }
                .modifier(CheckInPrompt(presented: $checkIn, requested: $requestCheckIn))
        }
    }

    private var todaysWorkout: WorkoutRecord? {
        store.workouts.first { Calendar.current.isDateInToday($0.date) }
    }
    private var restDay: Bool {
        store.preferences.planPaused || !store.runDays.contains(Calendar.current.component(.weekday, from: .now))
    }
    private var todaySubtitle: String {
        if store.safetyHold { return "A moment to put your health first." }
        if store.state.activeSession != nil { return "Your workout is ready when you are." }
        if todaysWorkout != nil { return "You showed up. Take a moment to recover." }
        if restDay { return store.preferences.planPaused ? "Your plan is paused. Return when you’re ready." : "Today: rest & recharge. Recovery is part of the plan." }
        return "Today: \(store.todaysKind == .walkRun ? "walk–run" : "easy walk") · \(store.todayPlan.minutes) min. Easy does it."
    }
    @ViewBuilder private var todayCard: some View {
        if store.safetyHold || store.state.activeSession != nil {
            workoutCard
        } else if let workout = todaysWorkout {
            VStack(alignment: .leading, spacing: 16) {
                Eyebrow(text: store.state.isDemo ? "Sample journey" : "Done today", color: RunStyle.positive(scheme))
                Label("You showed up.", systemImage: "checkmark.circle.fill").font(.title2.bold())
                Text("\(Int(workout.seconds / 60)) minutes moving. A little recovery goes a long way.")
                    .font(.subheadline).foregroundStyle(.secondary)
                CompletedWorkoutCardDetails(workout: workout, units: store.preferences.units)
                PrimaryButton(title: "Go again", symbol: "arrow.clockwise") { repeatedWorkout = workout }
                    .accessibilityIdentifier("today.goAgain")
                Button("Start a different workout") { sheet = .workout }
                    .font(.subheadline.weight(.semibold)).frame(minHeight: 44)
                Button("View today’s workout") { selectedWorkout = workout }.font(.subheadline.weight(.semibold)).frame(minHeight: 44)
            }.runCard()
        } else if restDay {
            VStack(alignment: .leading, spacing: 16) {
                Eyebrow(text: store.preferences.planPaused ? "Time off" : "Rest day")
                Label("Rest & recharge", systemImage: "leaf").font(.title2.bold())
                Text("Room for recovery. No streak to protect, no workout to make up. You can still choose a walk or Walk & Jog whenever you want.")
                    .font(.subheadline).foregroundStyle(.secondary)
                PrimaryButton(title: "Start an extra workout") { sheet = .workout }
                Button("Adjust my schedule") { sheet = .profile }.font(.subheadline.weight(.semibold)).frame(minHeight: 44)
            }.runCard()
        } else { workoutCard }
    }

    private var workoutCard: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                Text("TODAY'S WORKOUT").font(.caption.weight(.semibold)).tracking(1.5).foregroundStyle(RunStyle.orange)
                Spacer()
                Text("\(store.todayPlan.minutes) min").font(.caption).foregroundStyle(.secondary)
            }
            Text(store.safetyHold ? "Let's put recovery first" : store.todaysKind == .walkRun ? "Walk–run" : "Easy walk")
                .font(.title.weight(.medium)).tracking(-0.6)
            if store.safetyHold {
                Text("Your check-in includes warning symptoms. Hold off on exercise and seek medical advice.")
                    .font(.subheadline).foregroundStyle(.secondary)
                PrimaryButton(title: "Review check-in") { checkIn = true }
            } else {
                Text(store.todaysKind == .walkRun ? "Gentle jogs, with room to recover." : "Comfortable movement, at your pace.")
                    .font(.subheadline).foregroundStyle(.secondary)
                PlanTimeline(phases: store.todayPlan.phases)
                HStack(spacing: 16) { legend("Jog", color: RunStyle.orange); legend("Walk", color: .primary.opacity(0.28)) }
                Text(store.todayPlan.reason)
                    .font(.caption).padding(14).frame(maxWidth: .infinity, alignment: .leading)
                    .background(.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 16))
                Button { sheet = .science } label: {
                    Label("About this workout", systemImage: "info.circle").font(.subheadline.weight(.medium))
                }
                PrimaryButton(title: store.state.activeSession == nil ? "Start workout" : "Return to workout") { sheet = .workout }
                Text("Outdoor GPS or indoor timer · voice & lock-screen options").font(.caption2).foregroundStyle(.secondary).frame(maxWidth: .infinity)
            }
        }.runCard()
    }
    private func legend(_ title: String, color: Color) -> some View {
        HStack(spacing: 5) {
            Capsule().fill(color).frame(width: 16, height: 5)
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
    }
    private var weeklyButton: some View {
        Button { requestCheckIn = true } label: {
            HStack(spacing: 12) {
                IconBubble(symbol: store.currentCheckIn == nil ? "checklist" : "checkmark.seal.fill", color: RunStyle.blue)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Your weekly check-in").font(.headline)
                    Text(store.currentCheckIn == nil ? "A minute to listen to your body." : "Completed · view or edit your answers.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
            }.runCard()
        }.buttonStyle(.feedbackPlain)
    }
    @ViewBuilder private func sheetContent(_ destination: HomeSheet) -> some View {
        switch destination {
        case .profile: ProfileEditor(startFresh: store.state.isDemo)
        case .fitness: FitnessView()
        case .workout: WorkoutFlowView()
        case .science: ScienceView()
        }
    }
}
