import SwiftUI

struct FieldTestResultReveal: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var revealed = false
    let result: FitnessResult
    let previousAge: Double?
    let previousWasProfile: Bool
    let referenceSex: ReferenceSex

    private var newAge: Double { FitnessScience.cardioAge(vo2max: result.vo2max, sex: referenceSex) }
    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                Image(systemName: "heart.circle.fill")
                    .font(RunType.largeTitle).foregroundStyle(RunStyle.primaryText)
                    .padding(.top, 36)
                Text("Your cardio-age estimate").font(.title2.bold())
                ageComparison
                vo2Value
                Text("This compares your estimated fitness with the HUNT reference group, not your biological age.")
                    .font(.subheadline).foregroundStyle(.secondary)
                if result.fieldTest?.lowerConfidence == true {
                    Label("Lower confidence · GPS gaps", systemImage: "location.slash")
                        .font(RunType.subheadline).foregroundStyle(RunStyle.secondaryText)
                }
                Text("Next check in 5 weeks").font(.headline)
                PrimaryButton(title: "Done") { dismiss() }
                    .accessibilityIdentifier("fitnessTest.done")
            }
            .multilineTextAlignment(.center).padding(28)
            .frame(maxWidth: .infinity)
            .opacity(revealed ? 1 : 0)
            .offset(y: revealed || reduceMotion ? 0 : 18)
        }
        .emberScreen()
        .accessibilityIdentifier("fitnessTest.applied")
        .onAppear {
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.5)) { revealed = true }
        }
    }
    private var ageComparison: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 14)) : AnyLayout(HStackLayout(spacing: 20))
        return layout {
            VStack(spacing: 6) {
                Text(previousAge.map(FitnessScience.ageLabel) ?? "—")
                    .font(RunType.stat).monospacedDigit()
                Text(previousWasProfile ? "Previous profile estimate" : "Previous estimate")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Image(systemName: typeSize.isAccessibilitySize ? "arrow.down" : "arrow.right")
                .font(.title2).foregroundStyle(.secondary).accessibilityHidden(true)
            VStack(spacing: 6) {
                HeroNumber(value: FitnessScience.ageLabel(newAge))
                    .foregroundStyle(RunStyle.primaryText).minimumScaleFactor(0.7)
                Text("New estimate").font(.caption).foregroundStyle(.secondary)
            }
        }.accessibilityElement(children: .combine)
    }
    private var vo2Value: some View {
        VStack(spacing: 6) {
            StatView(value: result.vo2max.formatted(.number.precision(.fractionLength(0))),
                     unit: "mL/kg/min", label: "Estimated VO₂max")
        }
    }
}
