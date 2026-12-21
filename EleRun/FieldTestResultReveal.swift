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
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var appeared = false
    @State private var burst = false
    @State private var time = ClimbTime.at()
    /// The number while it counts from the old one to the new one.
    @State private var counting: Double?
    @State private var counted = false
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
        page.navigationTitle("Cardio age").navigationBarTitleDisplayMode(.inline).toolbar(.visible, for: .navigationBar)
            .accessibilityIdentifier("fitnessTest.applied")
            .onAppear(perform: acknowledge)
            .task(id: reduceMotion) { await count() }
    }
    @ViewBuilder private var page: some View {
        if let reading {
            let shown = reduceMotion || counted ? reading.age : counting ?? reading.previous ?? reading.age
            let sky = SummitLight.current(store.fitnessResults, profile: store.profile, isDemo: store.state.isDemo,
                                          through: reading.id, actualAge: reading.actualAge)
            ClimbPage(scene: ClimbScene(time: time, age: shown, mountain: store.mountain,
                                        summitLight: sky), label: spoken(reading)) {
                ClimbHeading(title: reading.heading, detail: reading.previousLine)
            } summit: {
                if reading.kind == .goalZone, !reduceMotion {
                    CardioRevealBurst().frame(width: 350, height: 350).scaleEffect(burst ? 1.1 : 0.2).opacity(burst ? 0 : 1)
                        .animation(.easeOut(duration: 2.2).delay(0.4), value: burst)
                }
            } panel: {
                VStack(spacing: Space.x16) {
                    message(reading)
                    stats(reading)
                    if let milestone, milestone.currentAge < milestone.previousAge, !store.state.isDemo {
                        CoachNote(moment: .fitness)
                    }
                    VStack(spacing: Space.x8) {
                        actions
                        notes(reading)
                    }
                }.climbPanel()
            }
        } else {
            ClimbPage(scene: ClimbScene(time: time), label: "Cardio age unavailable.") { } summit: { } panel: {
                VStack(spacing: Space.x16) {
                    Text("This fitness result is no longer available.").font(RunType.subheadline).foregroundStyle(RunStyle.climbText)
                    actions
                }.climbPanel()
            }
        }
    }
    private func spoken(_ reading: CardioRevealReading) -> String {
        let comparison = CardioComparison(cardioAge: reading.age, realAge: reading.actualAge).text
        let previous = reading.previous.map {
            " \(reading.previousIsProfile ? "Profile estimate" : "Previous result") \(FitnessScience.ageLabel($0))."
        } ?? ""
        return "Cardio age \(FitnessScience.ageLabel(reading.age)). You're \(reading.actualAge). \(comparison).\(previous)"
    }
    /// After a short pause the number counts to the new one, once.
    private func count() async {
        guard !reduceMotion, !counted, let reading, reading.previous != nil else { return }
        counting = reading.previous
        do {
            try await Task.sleep(for: .milliseconds(400))
            withAnimation(.easeOut(duration: 1.6)) { counting = reading.age }
            try await Task.sleep(for: .seconds(1.6))
            counted = true
        } catch { /* Left early: it counts again next time. */ }
    }
    private func message(_ reading: CardioRevealReading) -> some View {
        VStack(spacing: Space.x12) {
            Text(reading.chip).font(.subheadline.weight(.semibold))
                .foregroundStyle(reading.isPositive ? RunStyle.onGlass(RunStyle.positiveText) : RunStyle.primaryText)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Space.x16).padding(.vertical, Space.x8)
                .background(reading.isPositive ? RunStyle.goal.opacity(0.16) : .white.opacity(0.1),
                            in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            Text(reading.detail).font(RunType.subheadline).foregroundStyle(RunStyle.climbText)
                .fixedSize(horizontal: false, vertical: true)
        }.multilineTextAlignment(.center).frame(maxWidth: .infinity)
    }
    private func stats(_ reading: CardioRevealReading) -> some View {
        // Side by side, or one above the other when the text is too large for half the width.
        let stacked = typeSize.isAccessibilitySize
        let layout = stacked ? AnyLayout(VStackLayout(spacing: Space.x16)) : AnyLayout(HStackLayout(alignment: .top, spacing: Space.x16))
        return layout {
            VStack(spacing: Space.x4) {
                Text("VO₂max").font(RunType.caption).foregroundStyle(RunStyle.climbText)
                Text(reading.vo2.map { $0.formatted(.number.precision(.fractionLength(0))) } ?? "—").font(.title2.weight(.semibold))
                Text("mL/kg/min").font(RunType.caption).foregroundStyle(RunStyle.climbText)
                if let change = reading.vo2Change {
                    Text("\(CardioRevealReading.changeLabel(change)) since last check")
                        .font(RunType.caption).foregroundStyle(change > 0 ? RunStyle.onGlass(RunStyle.positiveText) : RunStyle.climbText)
                }
            }.frame(maxWidth: .infinity)
            Rectangle().fill(.white.opacity(0.18)).frame(width: stacked ? nil : 1, height: stacked ? 1 : nil)
            VStack(spacing: Space.x4) {
                Text("Next check").font(RunType.caption).foregroundStyle(RunStyle.climbText)
                Text("5 weeks").font(.title2.weight(.semibold))
            }.frame(maxWidth: .infinity)
        }.multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            .padding(Space.x16).frame(maxWidth: .infinity)
            .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
    }
    private func notes(_ reading: CardioRevealReading) -> some View {
        VStack(spacing: Space.x8) {
            if reading.lowerConfidence {
                Label("Lower confidence · GPS gaps", systemImage: "location.slash")
            }
            Text("This compares your estimated fitness with the HUNT reference group, not your biological age.")
                .fixedSize(horizontal: false, vertical: true)
        }.font(.footnote).foregroundStyle(RunStyle.climbText).multilineTextAlignment(.center).frame(maxWidth: .infinity)
    }
    private var actions: some View {
        VStack(spacing: Space.x8) {
            Button("Done") { dismiss() }.buttonStyle(ClimbButtonStyle()).accessibilityIdentifier("fitnessTest.done")
            Button { dismiss(); progressRequest?.wrappedValue = UUID() } label: {
                Text("See your trend").minimumTapTarget()
            }
                .font(RunType.subheadline).foregroundStyle(RunStyle.primaryText).buttonStyle(.plain)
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
