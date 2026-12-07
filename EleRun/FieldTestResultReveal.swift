import SwiftUI

extension EnvironmentValues {
    @Entry var progressRequest: Binding<UUID?>? = nil
}

/// One presentation for a just-saved test and a user-opened fitness milestone.
struct CardioAgeReveal: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.progressRequest) private var progressRequest
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false
    @State private var burst = false
    private let result: FitnessResult?
    private let milestone: FitnessMilestone?
    private let previousAge: Double?
    private let previousWasProfile: Bool
    private let referenceSex: ReferenceSex?

    init(result: FitnessResult, previousAge: Double?, previousWasProfile: Bool, referenceSex: ReferenceSex) {
        self.result = result
        self.milestone = nil
        self.previousAge = previousAge
        self.previousWasProfile = previousWasProfile
        self.referenceSex = referenceSex
    }
    init(milestone: FitnessMilestone) {
        self.milestone = milestone
        self.result = nil
        self.previousAge = nil
        self.previousWasProfile = false
        self.referenceSex = nil
    }
    private var reading: CardioRevealReading? {
        CardioRevealReading(result: result, milestone: milestone, history: store.fitnessResults, profile: store.profile,
                            previousAge: previousAge, previousWasProfile: previousWasProfile, referenceSex: referenceSex)
    }
    var body: some View {
        ScrollView {
            if let reading {
                VStack(spacing: Space.x24) {
                    completion(reading)
                    gauge(reading)
                    message(reading)
                    stats(reading)
                    notes(reading)
                    actions
                }.padding(.horizontal, Space.x24).padding(.top, Space.x24).padding(.bottom, Space.x32)
                    .frame(maxWidth: .infinity)
            } else {
                VStack(spacing: Space.x24) {
                    Text("This fitness result is no longer available.").foregroundStyle(RunStyle.secondaryText)
                    actions
                }.padding(Space.x24)
            }
        }.emberScreen()
            .navigationTitle("Cardio age").navigationBarTitleDisplayMode(.inline).toolbar(.visible, for: .navigationBar)
            .accessibilityIdentifier("fitnessTest.applied")
            .onAppear(perform: acknowledge)
    }
    private func completion(_ reading: CardioRevealReading) -> some View {
        VStack(spacing: Space.x8) {
            Image(systemName: "checkmark.circle.fill").font(.title).foregroundStyle(RunStyle.positiveText).accessibilityHidden(true)
            Text(reading.heading).font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
        }.multilineTextAlignment(.center)
    }
    private func gauge(_ reading: CardioRevealReading) -> some View {
        CardioAgeGauge(cardioAge: reading.age, realAge: reading.actualAge, previousAge: reading.previous,
                       isReveal: true, previousWasProfile: reading.previousIsProfile)
            .frame(maxWidth: .infinity)
            .background { AmbientGlow().allowsHitTesting(false) }
            .overlay {
                if reading.kind == .goalZone, !reduceMotion {
                    CardioRevealBurst().scaleEffect(burst ? 1.1 : 0.2).opacity(burst ? 0 : 1)
                        .animation(.easeOut(duration: 2.2).delay(0.4), value: burst)
                        .allowsHitTesting(false)
                }
            }
    }
    private func message(_ reading: CardioRevealReading) -> some View {
        VStack(spacing: Space.x12) {
            Label(reading.chip, systemImage: reading.symbol)
                .font(RunType.footnote).foregroundStyle(reading.isPositive ? RunStyle.positiveText : RunStyle.primaryText)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Space.x16).padding(.vertical, Space.x8)
                .background(reading.isPositive ? RunStyle.goal.opacity(0.12) : RunStyle.elevated, in: Capsule())
                .overlay(Capsule().strokeBorder(reading.isPositive ? .clear : RunStyle.border, lineWidth: 1))
            Text(reading.detail).font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }.multilineTextAlignment(.center).frame(maxWidth: .infinity)
    }
    private func stats(_ reading: CardioRevealReading) -> some View {
        HStack(alignment: .top, spacing: Space.x16) {
            VStack(spacing: Space.x8) {
                Text("VO₂max").font(RunType.caption).foregroundStyle(RunStyle.secondaryText)
                Text(reading.vo2.map { $0.formatted(.number.precision(.fractionLength(0))) } ?? "—").font(.title2.weight(.medium))
                Text("mL/kg/min").font(RunType.caption).foregroundStyle(RunStyle.secondaryText)
                if let change = reading.vo2Change {
                    Text("\(CardioRevealReading.changeLabel(change)) since last check")
                        .font(RunType.caption).foregroundStyle(change > 0 ? RunStyle.positiveText : RunStyle.secondaryText)
                }
            }.frame(maxWidth: .infinity)
            Rectangle().fill(RunStyle.border).frame(width: 1)
            VStack(spacing: Space.x8) {
                Text("Next check").font(RunType.caption).foregroundStyle(RunStyle.secondaryText)
                Text("5 weeks").font(.title2.weight(.medium))
            }.frame(maxWidth: .infinity)
        }.fixedSize(horizontal: false, vertical: true).emberCard()
    }
    private func notes(_ reading: CardioRevealReading) -> some View {
        VStack(spacing: Space.x8) {
            if reading.lowerConfidence {
                Label("Lower confidence · GPS gaps", systemImage: "location.slash")
            }
            Text("This compares your estimated fitness with the HUNT reference group, not your biological age.")
        }.font(RunType.caption).foregroundStyle(RunStyle.secondaryText).multilineTextAlignment(.center)
    }
    private var actions: some View {
        VStack(spacing: Space.x8) {
            Button("Done") { dismiss() }.buttonStyle(PrimaryButtonStyle()).accessibilityIdentifier("fitnessTest.done")
            Button { dismiss(); progressRequest?.wrappedValue = UUID() } label: {
                Text("See your trend").minimumTapTarget()
            }
                .font(RunType.footnote).foregroundStyle(RunStyle.accentText).frame(minHeight: 44)
                .accessibilityIdentifier("cardioReveal.trend")
        }
    }
    private func acknowledge() {
        guard !appeared, let reading else { return }
        appeared = true
        store.acknowledgeFitnessMilestone(reading.id)
        if reading.kind == .goalZone || reading.kind == .lower { AppHaptics.milestone() }
        burst = true
    }
}

private struct CardioRevealBurst: View {
    var body: some View {
        Canvas { context, size in
            let colors = [RunStyle.orange, RunStyle.goal, RunStyle.warmUp, Color.white]
            for index in 0..<48 {
                let angle = Double(index) * .pi * 2 / 48
                let radius = min(size.width, size.height) * (index.isMultiple(of: 3) ? 0.39 : 0.49)
                let center = CGPoint(x: size.width / 2 + cos(angle) * radius, y: size.height / 2 + sin(angle) * radius * 0.8)
                let dot = CGRect(x: center.x, y: center.y, width: index.isMultiple(of: 2) ? 4 : 3, height: 6)
                context.fill(Path(roundedRect: dot, cornerRadius: 2), with: .color(colors[index % colors.count]))
            }
        }.accessibilityHidden(true)
    }
}
