import SwiftUI

struct WorkoutFlowView: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @State private var kind: WorkoutKind = .walkRun
    @State private var review: WorkoutRecord?
    @State private var discard = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    if let session = store.state.activeSession {
                        ActiveWorkoutPanel(session: session)
                        sessionActions
                    } else { preparation }
                }.padding(24)
            }
            .background(RunStyle.canvas(scheme))
            .navigationTitle(store.state.activeSession == nil ? "Your next step" : "Your workout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .interactiveDismissDisabled(store.state.activeSession != nil)
            .sheet(item: $review, onDismiss: {
                if store.state.activeSession == nil { dismiss() }
            }) { workout in WorkoutEditor(record: workout, endingSession: true) }
            .confirmationDialog("Discard this workout?", isPresented: $discard, titleVisibility: .visible) {
                Button("Discard workout", role: .destructive) { store.discardSession(); dismiss() }
                Button("Keep workout", role: .cancel) { }
            } message: { Text("This timer session will not be added to your journal.") }
            .onAppear { if store.needsEasyDay { kind = .walk } }
        }
    }

    private var preparation: some View {
        VStack(alignment: .leading, spacing: 24) {
            Image(systemName: "figure.run.circle").font(.system(size: 70)).foregroundStyle(RunStyle.orange)
            Text("Show up for\nyour future self.").font(.system(.largeTitle, design: .rounded, weight: .bold))
            Text("A little movement, at a pace that feels right for you.").foregroundStyle(.secondary)
            Picker("Workout", selection: $kind) {
                ForEach(WorkoutKind.allCases) { item in Text(item.rawValue).tag(item) }
            }.pickerStyle(.segmented)
            planOverview
            Label("Timer + manual distance", systemImage: "timer").font(.headline)
            Text("This version times your session. It does not track GPS, detect stops, speak coaching cues, or provide lock-screen controls. Pause manually and enter distance from your treadmill or another tracker when you finish.")
                .font(.subheadline).foregroundStyle(.secondary)
            if store.safetyHold {
                Text("Your check-in includes warning symptoms. Pause exercise and seek medical advice before starting.")
                    .foregroundStyle(RunStyle.orange)
            } else {
                PrimaryButton(title: "Start \(kind.rawValue.lowercased())", symbol: "play.fill") { _ = store.beginSession(kind) }
            }
        }
    }

    private var planOverview: some View {
        VStack(alignment: .leading, spacing: 15) {
            Eyebrow(text: "20 minutes · conversational effort")
            planRow("01", "Warm up", "4 min · gentle walk")
            planRow("02", kind == .walkRun ? "Find your rhythm" : "Keep it comfortable",
                kind == .walkRun ? "6 × 1 min jog + 1 min walk" : "12 min · easy walk")
            planRow("03", "Cool down", "4 min · slow it down")
            Text("A conservative starting template, not a medical prescription. Adjust or stop if it doesn't feel right.")
                .font(.caption).foregroundStyle(.secondary)
        }.runCard()
    }
    private func planRow(_ number: String, _ title: String, _ detail: String) -> some View {
        HStack(spacing: 15) {
            Text(number).font(.system(.caption, design: .monospaced)).foregroundStyle(RunStyle.orange)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var sessionActions: some View {
        VStack(spacing: 16) {
            PrimaryButton(title: store.state.activeSession?.isPaused == true ? "Resume workout" : "Pause workout",
                symbol: store.state.activeSession?.isPaused == true ? "play.fill" : "pause.fill") { store.togglePause() }
            Button("End Workout", action: endWorkout).font(.headline).frame(maxWidth: .infinity, minHeight: 46)
            Button("Discard workout", role: .destructive) { discard = true }.font(.caption)
            Text("Closing this screen keeps the timer saved. Return from Today to resume or finish.")
                .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
    }

    private func endWorkout() {
        store.pauseSession()
        guard let session = store.state.activeSession else { return }
        review = WorkoutRecord(date: session.startedAt, title: session.kind.rawValue,
            seconds: session.elapsed(at: Date()), effort: .moderate)
    }
}

struct ActiveWorkoutPanel: View {
    let session: ActiveSession
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { timeline in
            panel(at: timeline.date)
        }
    }

    private func panel(at date: Date) -> some View {
        let elapsed = session.elapsed(at: date)
        let phase = session.phase(at: date)
        let completed = elapsed >= session.kind.totalSeconds
        return VStack(spacing: 24) {
            HStack {
                Label(session.isPaused ? "PAUSED" : completed ? "COMPLETE" : "TIMER WORKOUT", systemImage: session.isPaused ? "pause.circle" : "circle.fill")
                    .font(.system(.caption, design: .monospaced)).foregroundStyle(RunStyle.orange)
                Spacer()
                Text(session.kind.rawValue).font(.caption).foregroundStyle(.secondary)
            }
            ZStack {
                Circle().stroke(.primary.opacity(0.07), lineWidth: 12)
                Circle().trim(from: 0, to: elapsed / session.kind.totalSeconds)
                    .stroke(RunStyle.orange, style: StrokeStyle(lineWidth: 12, lineCap: .round)).rotationEffect(.degrees(-90))
                VStack(spacing: 9) {
                    Text(completed ? "You showed up." : phase.0.title).font(.title2.bold())
                    Text(WorkoutRecord.clock(elapsed)).font(.system(size: 55, weight: .semibold, design: .rounded)).monospacedDigit()
                    Text(completed ? "Ready to finish" : "\(WorkoutRecord.clock(phase.0.seconds - phase.1)) left in this phase")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }.frame(maxWidth: 290).aspectRatio(1, contentMode: .fit).padding(12)
            Text(completed ? "Take a moment to notice what you accomplished. Finish and save when you're ready." : phase.0.cue)
                .font(.title3.weight(.medium)).multilineTextAlignment(.center).frame(minHeight: 70)
            HStack {
                MetricTile(title: "Goal", value: "20", unit: "minutes")
                MetricTile(title: "Distance", value: "Manual", unit: "add when finished")
            }.runCard()
        }
    }
}
