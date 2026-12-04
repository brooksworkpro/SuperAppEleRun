import SwiftUI
import UIKit
import AudioToolbox

@MainActor
enum RewardFeedback {
    static func play(sound: Bool) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.6)
        if sound { AudioServicesPlaySystemSound(1057) }
    }
}

struct WorkoutSavedMoment: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    let workout: WorkoutRecord
    let unlocks: [RunnerUnlockStep]
    let medals: [RunBadge]
    let levelMessage: String?
    let done: () -> Void
    let goAgain: () -> Void
    @State private var confirmed = false
    @State private var rewardsVisible = false
    private var hasRewards: Bool { !unlocks.isEmpty || !medals.isEmpty || levelMessage != nil }

    var body: some View {
        Group {
            hero
            Section {
                WorkoutSummaryGrid(workout: workout, units: store.preferences.units).runCard()
                    .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
            }
            if let capture = workout.capture { WorkoutCaptureSection(capture: capture) }
            Section("Timing") { WorkoutClockTimes(workout: workout, includesDate: false) }
            if rewardsVisible && hasRewards { rewards }
            if store.state.activeSession == nil && !store.safetyHold {
                Section {
                    Button(action: goAgain) {
                        Label("Go again", systemImage: "arrow.clockwise")
                            .font(.headline).frame(maxWidth: .infinity, minHeight: 46)
                    }.accessibilityIdentifier("workout.savedGoAgain")
                    Text(workout.repeatPlan != nil
                         ? "Repeat these intervals or choose a different workout."
                         : "No saved intervals to repeat. Choose a new workout.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Section {
                PrimaryButton(title: "Done", symbol: "checkmark", action: done)
                    .accessibilityIdentifier("workout.savedContinue")
                    .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
            }
        }
    }

    private var hero: some View {
        Section {
            VStack(alignment: .leading, spacing: 12) {
                Label("Workout saved", systemImage: "checkmark.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(confirmed ? RunStyle.positive(scheme) : RunStyle.orange)
                    .scaleEffect(confirmed || reduceMotion ? 1 : 0.97)
                WorkoutDistanceHero(workout: workout, units: store.preferences.units)
            }.padding(.vertical, 4)
                .accessibilityIdentifier("workout.savedConfirmation")
                .task { await reveal() }
        }.listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
    }

    private var rewards: some View {
        Section("Added to your journey") {
            ForEach(unlocks) { step in
                HStack(spacing: 12) {
                    if let item = RunnerCatalog.item(step.id) {
                        RunnerStage(preview: item, animated: false).frame(width: 68, height: 76)
                    } else {
                        Image(systemName: step.kind == .pose ? "figure.run" : "circle.lefthalf.filled")
                            .font(.title2).foregroundStyle(RunStyle.orange).frame(width: 40)
                    }
                    Text("Added \(step.name) to your collection.").font(.subheadline)
                }
            }
            ForEach(medals) { medal in
                HStack(spacing: 12) {
                    BadgeEmblem(badge: medal).frame(width: 44, height: 48)
                    Text("You earned \(medal.title).").font(.subheadline)
                }
            }
            if let levelMessage { Text(levelMessage).font(.subheadline).foregroundStyle(.secondary) }
        }.transition(.opacity)
    }

    private func reveal() async {
        guard !confirmed else { return }
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.3)) { confirmed = true }
        UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.5)
        guard hasRewards else { return }
        do { try await Task.sleep(for: .milliseconds(600)) } catch { return }
        guard !Task.isCancelled else { return }
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.3)) { rewardsVisible = true }
        RewardFeedback.play(sound: store.runnerVault.soundEnabled)
        // Only acknowledge actual newly earned options shown here; old pending items stay available.
        if !unlocks.isEmpty { store.acknowledgeRunnerRewards(unlocks.map(\.id)) }
    }
}
