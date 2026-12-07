import SwiftUI

private struct ReviewReduceMotionKey: EnvironmentKey { static let defaultValue: Bool? = nil }
extension EnvironmentValues {
    var reviewReduceMotion: Bool? {
        get { self[ReviewReduceMotionKey.self] }
        set { self[ReviewReduceMotionKey.self] = newValue }
    }
}

// Temporary non-saving review harness. Removed before committing.
struct StepSevenReview: View {
    @State private var sample = EleRunStore(reviewSample: true)
    @State private var fresh = EleRunStore(reviewSample: false)
    var body: some View {
        NavigationStack {
            List {
                NavigationLink("Stride frames · 250 pt") { StrideFrameReview().environment(sample) }
                NavigationLink("Chooser · looping / paused") { RunnerBodyChooser().environment(fresh) }
                NavigationLink("Chooser · Reduce Motion") { RunnerBodyChooser().environment(fresh).environment(\.reviewReduceMotion, true) }
                NavigationLink("Awards · sample") { AwardsView().environment(sample) }
                NavigationLink("Awards · fresh") { AwardsView().environment(fresh) }
                NavigationLink("Medal sizes") { MedalSizeReview().environment(sample) }
            }.navigationTitle("Step 7 review")
        }.preferredColorScheme(.dark)
    }
}

private struct StrideFrameReview: View {
    @Environment(EleRunStore.self) private var store
    @State private var phase = 0.0
    private let phases = [0.0, 0.25, 0.5, 0.75]
    var body: some View {
        VStack(spacing: 8) {
            Picker("Stride phase", selection: $phase) {
                ForEach(phases, id: \.self) { Text($0.formatted(.number.precision(.fractionLength(2)))).tag($0) }
            }.pickerStyle(.segmented).padding(.horizontal)
            ForEach(RunnerBody.allCases) { body in
                VStack(spacing: 0) {
                    Text("\(body.title) · phase \(phase.formatted()) · 250 pt").font(.caption)
                    RunnerAvatar(vault: store.runnerVault, phase: phase, animated: true, glow: RunStyle.orange, pose: "stride", bodyChoice: body)
                        .frame(height: 250).background(RunnerStageGlow())
                }
            }
            Spacer(minLength: 0)
        }.background(.black).navigationTitle("Stride frames").navigationBarTitleDisplayMode(.inline)
    }
}

private struct MedalSizeReview: View {
    @Environment(EleRunStore.self) private var store
    var body: some View {
        let badges = RunBadge.badges(store: store)
        ScrollView {
            VStack(spacing: 24) {
                if let first = badges.first(where: { $0.id == "first" }) {
                    BadgeDetail(badge: first).frame(height: 420)
                    WorkoutSummaryRewards(unlocks: [], medals: [first], levelMessage: nil)
                }
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 26) {
                    ForEach(badges) { badge in
                        VStack {
                            BadgeEmblem(badge: badge).frame(width: 84, height: 84)
                            Text(badge.title).font(.caption)
                        }
                    }
                }
            }.padding(20)
        }.background(.black).navigationTitle("Medal sizes")
    }
}
