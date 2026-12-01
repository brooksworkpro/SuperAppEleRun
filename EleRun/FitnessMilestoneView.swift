import SwiftUI
import UIKit

struct FitnessProgressCard: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @State private var milestone: FitnessMilestone?
    @State private var showProfile = false
    private var progress: FitnessProgress { store.fitnessProgress }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                IconBubble(symbol: progress.atOwnAge ? "sparkles" : "waveform.path", color: progress.improved ? RunStyle.positive(scheme) : RunStyle.blue)
                VStack(alignment: .leading, spacing: 4) {
                    Eyebrow(text: progress.isProfileEstimate ? "Profile estimate" : "Fitness results")
                    Text(progress.title).font(.headline)
                }
            }
            Text(progress.detail).font(.caption).foregroundStyle(.secondary)
            if store.fitnessResults.isEmpty {
                Button(store.isProfileEstimate ? "Update profile estimate" : "Complete profile for an estimate") { showProfile = true }
                    .font(.subheadline.weight(.semibold)).frame(minHeight: 44)
            }
            if !store.state.isDemo, let pending = store.state.fitnessJourney?.pending {
                Button { milestone = pending } label: {
                    Label("A milestone to celebrate", systemImage: "party.popper.fill")
                        .font(.subheadline.weight(.semibold)).frame(minHeight: 44)
                }
            }
        }.runCard()
            .sheet(item: $milestone) { FitnessMilestoneView(milestone: $0) }
            .sheet(isPresented: $showProfile) { ProfileEditor(startFresh: false) }
    }
}

struct FitnessMilestoneView: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var revealed = false
    let milestone: FitnessMilestone
    private var accent: Color { milestone.reachedOwnAge ? RunStyle.positive(scheme) : RunStyle.blue }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    Text(milestone.reachedOwnAge ? "A PERSONAL MILESTONE" : "PROGRESS WORTH NOTICING")
                        .font(.caption.weight(.semibold)).tracking(2).foregroundStyle(accent)
                    celebrationStage
                    heading
                    comparison
                    encouragement
                    PrimaryButton(title: "Done") { dismiss() }
                }.padding(26).padding(.top, 22).padding(.bottom, 20)
            }.background(RunStyle.canvas(scheme))
                .navigationTitle("Fitness result").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
                .onAppear(perform: celebrate)
        }
    }
    private var celebrationStage: some View {
        ZStack {
            MilestoneBurst(grand: milestone.reachedOwnAge)
                .scaleEffect(reduceMotion ? 1 : revealed ? 1 : 0.2)
                .opacity(reduceMotion ? 0.6 : revealed ? 0 : 1)
                .animation(reduceMotion ? nil : .easeOut(duration: 2.2), value: revealed)
            Circle().fill(RadialGradient(colors: [accent.opacity(0.25), accent.opacity(0.02)], center: .center, startRadius: 0, endRadius: 110))
                .frame(width: 200, height: 200)
            Circle().stroke(accent.opacity(0.5), lineWidth: 2).frame(width: 180, height: 180)
            VStack(spacing: 8) {
                Image(systemName: milestone.reachedOwnAge ? "sparkles" : "arrow.down.heart.fill")
                    .font(.title2).foregroundStyle(accent)
                Text(FitnessScience.ageLabel(milestone.currentAge)).font(.system(size: 70, weight: .light)).monospacedDigit()
                Text("ESTIMATED CARDIO AGE").font(.system(size: 9, weight: .semibold)).tracking(1)
            }
        }.frame(height: 230).frame(maxWidth: .infinity)
            .scaleEffect(revealed || reduceMotion ? 1 : 0.92)
            .animation(reduceMotion ? nil : .spring(response: 0.6, dampingFraction: 0.75), value: revealed)
            .accessibilityElement(children: .combine)
    }
    private var heading: some View {
        VStack(spacing: 12) {
            Text(milestone.reachedOwnAge ? "Your estimate is\nat or below your age." : "A new result.\nA lower estimate.")
                .font(.largeTitle.weight(.semibold)).tracking(-1)
            Text(milestone.reachedOwnAge
                 ? "Your latest result gives a cardio-age comparison at or below \(milestone.actualAge), using the HUNT study averages."
                 : "Your latest fitness result gives a lower cardio-age comparison than your earlier result from the same source.")
                .font(.subheadline).foregroundStyle(.secondary)
        }.multilineTextAlignment(.center)
    }
    private var comparison: some View {
        HStack {
            value("Previous", FitnessScience.ageLabel(milestone.previousAge))
            Spacer()
            Image(systemName: "arrow.right").foregroundStyle(accent)
            Spacer()
            value("Latest", FitnessScience.ageLabel(milestone.currentAge))
        }.padding(20).background(accent.opacity(0.07), in: RoundedRectangle(cornerRadius: 22))
    }
    private func value(_ title: String, _ number: String) -> some View {
        VStack(spacing: 6) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(number).font(.title.weight(.medium)).monospacedDigit()
        }
    }
    private var encouragement: some View {
        VStack(spacing: 10) {
            Text("Keep the habit. Make room for recovery.").font(.headline)
            Text("No extra workout needed to celebrate. Notice what feels easier, take your rest days, and compare future results using the same method.")
                .font(.subheadline).foregroundStyle(.secondary)
            Text("\(milestone.source) · \(milestone.date.formatted(date: .abbreviated, time: .omitted))\nHUNT reference estimate, not biological age or proof of a medical change.")
                .font(.caption2).foregroundStyle(.secondary)
        }.multilineTextAlignment(.center)
    }
    private func celebrate() {
        store.acknowledgeFitnessMilestone(milestone.id)
        guard !revealed else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        revealed = true
    }
}

private struct MilestoneBurst: View {
    let grand: Bool
    var body: some View {
        Canvas { context, size in
            let colors = [Color(hex: 0xFF5A1F), Color(hex: 0x2FB6FF), Color(hex: 0x34C98A), Color(hex: 0xCCA04B)]
            let count = grand ? 48 : 24
            for index in 0..<count {
                let angle = Double(index) * .pi * 2 / Double(count)
                let radius: Double = 150 * (index.isMultiple(of: 3) ? 0.8 : 1)
                let center = CGPoint(x: size.width / 2 + cos(angle) * radius,
                                     y: size.height / 2 + sin(angle) * radius * 0.75)
                let dot = CGRect(x: center.x, y: center.y, width: index.isMultiple(of: 2) ? 4 : 3, height: 6)
                context.fill(Path(roundedRect: dot, cornerRadius: 2), with: .color(colors[index % colors.count]))
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}
