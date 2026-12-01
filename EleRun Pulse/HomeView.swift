import SwiftUI

private enum HomeSheet: String, Identifiable {
    case profile, fitness, workout, science
    var id: String { rawValue }
}

struct HomeView: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @State private var sheet: HomeSheet?
    @State private var checkIn = false
    @State private var requestCheckIn = false
    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        let time = hour < 12 ? "Morning" : hour < 17 ? "Afternoon" : "Evening"
        return "\(time), \(store.profile.name.isEmpty ? "runner" : store.profile.name)"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    PageHeader(title: greeting, subtitle: "Today: \(store.todaysKind == .walkRun ? "walk–run" : "easy walk") · \(store.sessionMinutes) min. Easy does it.") { requestCheckIn = true }
                    if store.state.isDemo { DemoBanner { sheet = .profile } }
                    CardioAgeCard { sheet = .fitness }
                    WeekActivityCard()
                    workoutCard
                    weeklyButton
                }.padding(.horizontal, 20).padding(.bottom, 28)
            }.background(RunStyle.canvas(scheme))
                .toolbar(.hidden, for: .navigationBar)
                .sheet(item: $sheet) { sheetContent($0) }
                .sheet(isPresented: $checkIn) { CheckInEditor() }
                .modifier(CheckInPrompt(presented: $checkIn, requested: $requestCheckIn))
        }
    }

    private var workoutCard: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                Text("TODAY'S RUN").font(.caption.weight(.semibold)).tracking(1.5).foregroundStyle(RunStyle.orange)
                Spacer()
                Text("\(store.sessionMinutes) min").font(.caption).foregroundStyle(.secondary)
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
                IntervalStrip(kind: store.todaysKind, minutes: store.sessionMinutes)
                HStack(spacing: 16) { legend("Jog", color: RunStyle.orange); legend("Walk", color: .primary.opacity(0.28)) }
                Text(store.needsEasyDay ? "Your check-in suggests taking it easy today. Recovery is progress, too." : "Start gently. Keep a pace where you can still hold a conversation.")
                    .font(.caption).padding(14).frame(maxWidth: .infinity, alignment: .leading)
                    .background(.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 16))
                Button { sheet = .science } label: {
                    Label("Why this run?", systemImage: "info.circle").font(.subheadline.weight(.medium))
                }
                PrimaryButton(title: store.state.activeSession == nil ? "Start run" : "Return to workout") { sheet = .workout }
                Text("Timer + manual distance").font(.caption2).foregroundStyle(.secondary).frame(maxWidth: .infinity)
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
        }.buttonStyle(.plain)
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
