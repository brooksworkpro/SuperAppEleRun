import SwiftUI
import UIKit

struct FirstRunResult: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    let alreadyRevealed: Bool
    let buildPlan: () -> Void
    @State private var entered = false
    @State private var time = ClimbTime.at()
    @State private var sceneVisible = false
    /// The number on its way up; nil before it starts.
    @State private var counting: Double?
    @State private var risen = false
    @State private var numberVisible = false
    @State private var pops = 0
    @State private var landed = false
    @State private var headlineVisible = false
    @State private var subtitleVisible = false
    @State private var sourceVisible = false
    @State private var actionsVisible = false
    @State private var announced = false
    private var age: Double? { store.cardioAge.flatMap { $0.isFinite ? $0 : nil } }
    private var instant: Bool { reduceMotion || voiceOver }
    private var finalState: Bool { alreadyRevealed || instant || age == nil }
    private var difference: Int { Int((age ?? Double(store.profile.age)).rounded()) - store.profile.age }
    private var comparison: String {
        CardioComparison(cardioAge: age ?? Double(store.profile.age), realAge: store.profile.age).text
    }
    private var spoken: String {
        guard let age else { return "Cardio age unavailable. You're \(store.profile.age). Complete your profile for an estimate." }
        return "Cardio age \(FitnessScience.ageLabel(age)). You're \(store.profile.age). \(comparison)."
    }
    private var explanation: String {
        guard let age else { return "Check your waist and resting heart rate in Profile." }
        if age <= 25 { return "Your heart and lungs are as fit as an average 25-year-old’s, or better." }
        if age >= 75 { return "Your heart and lungs work like an average 75-year-old’s or older. Your plan starts gently and builds from here." }
        let start = "Your heart and lungs work like an average \(Int(age.rounded()))-year-old’s."
        if difference > 0 { return start + " Your plan is built to bring that number down." }
        if difference == 0 { return start + " Your plan helps you get below it." }
        return start + " Your plan helps you keep it there."
    }
    /// The sunrise: the number starts behind the mountain and rises as it counts to the cardio age.
    private var scene: ClimbScene {
        var scene = ClimbScene(time: time, age: finalState ? age : counting ?? Double(store.profile.age))
        guard !finalState else { return scene }
        scene.numberDrop = risen ? 0 : 150
        scene.numberOpacity = numberVisible ? 1 : 0
        scene.numberPops = pops
        return scene
    }
    var body: some View {
        ClimbPage(scene: scene, label: spoken, sceneOpacity: finalState || sceneVisible ? 1 : 0) {
            ClimbHeading(title: "Your cardio age").opacity(finalState || sceneVisible ? 1 : 0)
        } summit: {
            if !finalState { ClimbLanding(goalZone: difference < 0, landed: landed) }
        } panel: {
            VStack(spacing: Space.x16) {
                headline.revealItem(visible: finalState || headlineVisible)
                // “47-year-old’s” stays on one line.
                Text(explanation.replacingOccurrences(of: "-", with: "\u{2011}")).accessibilityLabel(explanation)
                    .font(RunType.subheadline).foregroundStyle(RunStyle.climbText).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .revealItem(visible: finalState || subtitleVisible)
                VStack(spacing: Space.x16) {
                    Rectangle().fill(.white.opacity(0.14)).frame(height: 1)
                    source
                }.revealItem(visible: finalState || sourceVisible)
                Button("Build my plan", action: buildPlan).buttonStyle(ClimbButtonStyle())
                    .disabled(!finalState && !actionsVisible)
                    .revealItem(visible: finalState || actionsVisible)
            }.climbPanel().opacity(finalState || headlineVisible ? 1 : 0)
        }
        .toolbar(.hidden, for: .navigationBar)
        .task(id: instant) { await enter() }
        .task(id: landed) { await revealCopy() }
    }
    private var headline: some View {
        VStack(spacing: Space.x12) {
            ClimbTitle(age == nil ? "We couldn’t estimate yet" : comparison)
                .multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
            if age != nil && difference < 0 {
                Text("In your goal zone").font(.footnote.weight(.semibold)).foregroundStyle(RunStyle.onGlass(RunStyle.positiveText))
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(RunStyle.goal.opacity(0.12), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
        }
    }
    private var source: some View {
        VStack(alignment: .leading, spacing: Space.x4) {
            if store.isProfileEstimate {
                Text("Estimated from your profile · HUNT fitness study").fontWeight(.semibold).foregroundStyle(RunStyle.primaryText)
                Text("For a measured result, take the 1-mile walk test in Progress anytime.")
            } else { Text(store.fitnessEstimateCaption) }
        }.font(.footnote).foregroundStyle(RunStyle.climbText)
            .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
    }
    @MainActor private func enter() async {
        if instant && !alreadyRevealed && !announced {
            announced = true
            let message = age.map { "Your cardio age is \(FitnessScience.ageLabel($0)). \(comparison)." }
                ?? "We couldn’t estimate yet. Check your waist and resting heart rate in Profile."
            UIAccessibility.post(notification: .announcement, argument: message)
        }
        guard !entered else { return }
        entered = true
        guard !finalState, let age else { return }
        withAnimation(.easeOut(duration: 0.6)) { sceneVisible = true }
        do {
            try await Task.sleep(for: .milliseconds(400))
            withAnimation(.easeOut(duration: 0.5)) { numberVisible = true }
            withAnimation(.easeOut(duration: 1.4)) { (counting, risen) = (age, true) }
            try await Task.sleep(for: .seconds(1.4))
        } catch { /* Reduce Motion or VoiceOver came on: the final state shows. */ }
        land()
    }
    @MainActor private func land() {
        guard !landed else { return }
        landed = true
        guard !finalState else { return }
        pops += 1
        ControlFeedback.reading()
    }
    @MainActor private func revealCopy() async {
        guard landed, !finalState else { return }
        do {
            try await Task.sleep(for: .milliseconds(300))
            withAnimation(.easeOut(duration: 0.55)) { headlineVisible = true }
            try await Task.sleep(for: .milliseconds(200))
            withAnimation(.easeOut(duration: 0.55)) { subtitleVisible = true }
            try await Task.sleep(for: .milliseconds(300))
            withAnimation(.easeOut(duration: 0.55)) { sourceVisible = true }
            try await Task.sleep(for: .milliseconds(300))
            withAnimation(.easeOut(duration: 0.55)) { actionsVisible = true }
        } catch { /* Navigation cancels remaining presentation work. */ }
    }
}

private extension View {
    func revealItem(visible: Bool) -> some View {
        opacity(visible ? 1 : 0).offset(y: visible ? 0 : 12)
            .allowsHitTesting(visible).accessibilityHidden(!visible)
    }
}
