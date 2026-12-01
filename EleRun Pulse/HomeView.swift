import SwiftUI

private enum HomeSheet: String, Identifiable {
    case profile, fitness, checkIn, workout, science
    var id: String { rawValue }
}

struct HomeView: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @State private var sheet: HomeSheet?
    @State private var completedCheckIn = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header
                    greeting
                    if store.state.isDemo { DemoBanner { sheet = .profile } }
                    CardioAgeCard { sheet = .fitness }
                    WeekActivityCard()
                    workoutSection
                    checkInButton
                    scienceButton
                }
                .padding(.horizontal, 22).padding(.bottom, 26)
            }
            .background(RunStyle.canvas(scheme))
            .toolbar(.hidden, for: .navigationBar)
            .sheet(item: $sheet) { destination in sheetContent(destination) }
            .alert("You're checked in for this week", isPresented: $completedCheckIn) {
                Button("Edit check-in") { sheet = .checkIn }
                Button("Not now", role: .cancel) { }
            } message: { Text("Your answers are saved. Would you like to view or change them?") }
        }
    }

    private var header: some View {
        HStack(spacing: 7) {
            Image(systemName: "waveform.path.ecg").foregroundStyle(RunStyle.orange).font(.title2.bold())
            Text("EleRun").font(.system(.title2, design: .rounded, weight: .heavy)).italic()
            Spacer()
            Text("100% FREE").font(.system(.caption2, design: .monospaced, weight: .bold))
                .foregroundStyle(RunStyle.positive(scheme)).padding(.horizontal, 10).padding(.vertical, 7)
                .background(RunStyle.green.opacity(0.09), in: Capsule())
            Button { sheet = .profile } label: {
                Image(systemName: "person.crop.circle").font(.title).foregroundStyle(.primary.opacity(0.7))
                    .frame(width: 44, height: 44)
            }.accessibilityLabel("Edit your measurements")
        }.padding(.top, 6)
    }

    private var greeting: some View {
        VStack(alignment: .leading, spacing: 7) {
            Eyebrow(text: "\(Date().formatted(.dateTime.weekday(.wide))) · YOUR PACE. YOUR PROGRESS.")
            Text("A stronger heart\nstarts with you.")
                .font(.system(.largeTitle, design: .rounded, weight: .bold)).tracking(-1)
        }
    }

    private var workoutSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeading(title: "Made for today", detail: "20 MIN")
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top, spacing: 14) {
                    Image(systemName: store.safetyHold ? "heart.text.clipboard" : "figure.run")
                        .font(.system(size: 28)).foregroundStyle(RunStyle.orange)
                        .frame(width: 54, height: 60)
                        .background(RunStyle.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 17))
                    VStack(alignment: .leading, spacing: 6) {
                        Text(workoutTitle).font(.title3.bold())
                        Text(workoutDetail).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                if store.safetyHold {
                    PrimaryButton(title: "Review your check-in", symbol: "heart.text.clipboard") { sheet = .checkIn }
                } else {
                    HStack(spacing: 6) {
                        Circle().fill(RunStyle.positive(scheme)).frame(width: 6, height: 6)
                        Text("Conversational effort").font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Text("TIMER + MANUAL").font(.system(.caption2, design: .monospaced)).foregroundStyle(.secondary)
                    }
                    PrimaryButton(title: store.state.activeSession == nil ? "Let's move" : "Return to workout", symbol: "play.fill") {
                        sheet = .workout
                    }
                }
            }.runCard()
        }
    }

    private var workoutTitle: String {
        if store.safetyHold { return "Let's put recovery first" }
        if store.state.activeSession != nil { return "Your workout is waiting" }
        return store.needsEasyDay ? "An easy day is a good day" : "Small steps. Stronger you."
    }
    private var workoutDetail: String {
        if store.safetyHold { return "You've reported warning symptoms. Hold off on exercise and seek medical advice." }
        return store.needsEasyDay ? "A gentle walk, at your pace. Listen to how you feel." : "A gentle walk & jog. Build consistency, not speed."
    }

    private var checkInButton: some View {
        Button {
            if store.currentCheckIn != nil { completedCheckIn = true } else { sheet = .checkIn }
        } label: {
            HStack(spacing: 14) {
                Image(systemName: store.currentCheckIn == nil ? "heart.text.clipboard" : "checkmark.seal.fill")
                    .font(.title2).foregroundStyle(RunStyle.purple)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Your weekly check-in").font(.headline)
                    Text(store.currentCheckIn == nil ? "How are you really feeling?" : "All done. View or edit your answers.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "arrow.up.right").foregroundStyle(.secondary)
            }.runCard().contentShape(Rectangle())
        }.buttonStyle(.plain)
    }

    private var scienceButton: some View {
        Button { sheet = .science } label: {
            HStack {
                Image(systemName: "atom").foregroundStyle(RunStyle.orange)
                Text("Built on science. Built around you.").font(.caption.weight(.medium))
                Spacer()
                Image(systemName: "arrow.right").font(.caption)
            }.foregroundStyle(.secondary).padding(.vertical, 8)
        }.buttonStyle(.plain)
    }

    @ViewBuilder private func sheetContent(_ destination: HomeSheet) -> some View {
        switch destination {
        case .profile: ProfileEditor(startFresh: store.state.isDemo)
        case .fitness: FitnessView()
        case .checkIn: CheckInEditor()
        case .workout: WorkoutFlowView()
        case .science: ScienceView()
        }
    }
}
