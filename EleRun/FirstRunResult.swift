import SwiftUI
import UIKit

struct FirstRunResult: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    let alreadyRevealed: Bool
    let buildPlan: () -> Void
    @State private var entered = false
    @State private var ambientVisible = false
    @State private var dialVisible = false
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
        if difference == 0 { return "Right at your age" }
        let years = "\(abs(difference)) \(abs(difference) == 1 ? "year" : "years")"
        return difference > 0 ? "\(years) above your age" : "\(years) younger than your age"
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
    var body: some View {
        FirstRunPage(ambientOpacity: finalState || ambientVisible ? 1 : 0) {
            VStack(spacing: 24) {
                dial
                headline.revealItem(visible: finalState || headlineVisible)
                Text(explanation).foregroundStyle(RunStyle.secondaryText).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .revealItem(visible: finalState || subtitleVisible)
                source.revealItem(visible: finalState || sourceVisible)
            }
        } actions: {
            PrimaryButton(title: "Build my plan", action: buildPlan)
                .disabled(!finalState && !actionsVisible)
                .revealItem(visible: finalState || actionsVisible)
        }
        .task(id: instant) { enter() }
        .task(id: landed) { await revealCopy() }
    }
    private var dial: some View {
        CardioAgeGauge(cardioAge: age, realAge: store.profile.age, restingHeartRate: Double(store.profile.restingHR),
                       isReveal: true, showsFinalState: finalState, travelsFromRealAge: true, onLanded: land)
            .environment(\.accessibilityReduceMotion, instant)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .background {
                if let age {
                    FirstRunRevealEffects(age: age, goalZone: difference < 0, landed: landed, finalState: finalState)
                }
            }
            .opacity(finalState || dialVisible ? 1 : 0)
            .scaleEffect(finalState || dialVisible ? 1 : 0.96)
            .frame(maxWidth: .infinity).padding(.top, 20)
    }
    private var headline: some View {
        VStack(spacing: 16) {
            Text(age == nil ? "We couldn’t estimate yet" : comparison)
                .font(.title.bold()).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            if age != nil && difference < 0 {
                Text("In your goal zone").font(.footnote.weight(.semibold)).foregroundStyle(RunStyle.goal)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(RunStyle.goal.opacity(0.12), in: Capsule())
            }
        }
    }
    private var source: some View {
        VStack(alignment: .leading, spacing: 10) {
            if store.isProfileEstimate {
                Text("Estimated from your profile · HUNT fitness study").font(.footnote.weight(.semibold))
                Text("For a measured result, take the 1-mile walk test in Progress anytime.")
                    .font(.footnote).foregroundStyle(RunStyle.secondaryText)
            } else { Text(store.fitnessEstimateCaption).font(.footnote).foregroundStyle(RunStyle.secondaryText) }
        }.fixedSize(horizontal: false, vertical: true).emberCard()
    }
    @MainActor private func enter() {
        if instant && !alreadyRevealed && !announced {
            announced = true
            let message = age.map { "Your cardio age is \(FitnessScience.ageLabel($0)). \(comparison)." }
                ?? "We couldn’t estimate yet. Check your waist and resting heart rate in Profile."
            UIAccessibility.post(notification: .announcement, argument: message)
        }
        guard !entered else { return }
        entered = true
        guard !finalState else { return }
        withAnimation(.easeOut(duration: 0.6)) { ambientVisible = true }
        withAnimation(.easeOut(duration: 0.4)) { dialVisible = true }
    }
    @MainActor private func land() {
        guard !landed else { return }
        landed = true
        if !finalState { ControlFeedback.reading() }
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
