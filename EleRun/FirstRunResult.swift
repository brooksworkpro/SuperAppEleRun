import SwiftUI

struct FirstRunResult: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let alreadyRevealed: Bool
    let buildPlan: () -> Void
    private var age: Double? { store.cardioAge }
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
        FirstRunPage {
            VStack(spacing: 24) {
                CardioAgeGauge(cardioAge: age, realAge: store.profile.age, restingHeartRate: Double(store.profile.restingHR), isReveal: true)
                    .environment(\.accessibilityReduceMotion, reduceMotion || alreadyRevealed)
                    .frame(maxWidth: .infinity).padding(.top, 20)
                Text(age == nil ? "We couldn’t estimate yet" : comparison)
                    .font(.title.bold()).multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
                if age != nil && difference < 0 {
                    Text("In your goal zone").font(.footnote.weight(.semibold)).foregroundStyle(RunStyle.goal)
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .background(RunStyle.goal.opacity(0.12), in: Capsule())
                }
                Text(explanation).foregroundStyle(RunStyle.secondaryText).multilineTextAlignment(.center)
                source
            }
        } actions: {
            PrimaryButton(title: "Build my plan", action: buildPlan)
        }
    }
    private var source: some View {
        VStack(alignment: .leading, spacing: 10) {
            if store.isProfileEstimate {
                Text("Estimated from your profile · HUNT fitness study").font(.footnote.weight(.semibold))
                Text("For a measured result, take the 1-mile walk test in Progress anytime.")
                    .font(.footnote).foregroundStyle(RunStyle.secondaryText)
            } else { Text(store.fitnessEstimateCaption).font(.footnote).foregroundStyle(RunStyle.secondaryText) }
        }.emberCard()
    }
}
