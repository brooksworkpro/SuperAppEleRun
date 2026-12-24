import SwiftUI

struct FitnessTrendCard: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .largeTitle) private var numberSize = 64.0
    let action: () -> Void
    let profileAction: () -> Void
    let milestoneAction: (FitnessMilestone) -> Void
    private var latest: FitnessResult? { store.fitnessResults.last }
    private var vo2Change: Double? {
        guard let latest, let previous = store.fitnessResults.last(where: { $0.date < latest.date && $0.source == latest.source }) else { return nil }
        return latest.vo2max - previous.vo2max
    }
    /// 5 weeks after the latest result; 2 weeks after a lower check with missed sessions or a break.
    private var nextCheck: Date? { FitnessChecks.nextCheck(latest: latest, reviews: store.fitnessReviews) }
    private var actionTitle: String {
        guard let nextCheck else { return "Take the 1-mile walk test" }
        if nextCheck <= .now { return "Next walk test · Due now" }
        let weeks = max(1, Int(ceil(nextCheck.timeIntervalSinceNow / (7 * 86400))))
        return "Next walk test · In \(weeks) \(weeks == 1 ? "week" : "weeks")"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.x16) {
            Button(action: action) {
                VStack(alignment: .leading, spacing: Space.x16) {
                    header
                    reading
                    ProgressAgeChart()
                    legend
                }.contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityHint("Open Fitness")
            CardioGoalRow(showsCheck: true)
            if store.cardioAge == nil {
                Button(action: profileAction) { Text("Complete your profile for an estimate").minimumTapTarget() }
                    .font(RunType.footnote).foregroundStyle(RunStyle.accentText).frame(minHeight: 44)
            }
            if !store.state.isDemo, let pending = store.state.fitnessJourney?.pending {
                Button { milestoneAction(pending) } label: { Chip(title: "A milestone to celebrate", symbol: "party.popper").minimumTapTarget() }
                    .buttonStyle(.plain)
            }
            testAction
        }.emberCard(accentTop: true)
    }
    private var header: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Space.x8) { Text("Cardio age").font(RunType.headline); Spacer(minLength: 0); sourceChip }
            VStack(alignment: .leading, spacing: Space.x8) { Text("Cardio age").font(RunType.headline); sourceChip }
        }
    }
    private var sourceChip: some View {
        Text(latest.map { "Measured · \($0.date.formatted(.dateTime.month(.abbreviated).day()))" } ?? "Profile estimate")
            .font(RunType.caption).foregroundStyle(latest == nil ? RunStyle.secondaryText : RunStyle.positiveText)
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(latest == nil ? .clear : RunStyle.goal.opacity(0.12), in: Capsule())
            .overlay(Capsule().strokeBorder(latest == nil ? RunStyle.border : .clear, lineWidth: 1))
    }
    private var reading: some View {
        AdaptiveRow {
            HStack(alignment: .firstTextBaseline, spacing: Space.x4) {
                Text(store.cardioAge.map(FitnessScience.ageLabel) ?? "—").font(.system(size: numberSize, weight: .light))
                    .monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                    .shadow(color: RunStyle.orange.opacity(0.35), radius: 18)
                Text("years").font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
            }
            Spacer(minLength: 0)
            VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing, spacing: Space.x4) {
                Text("VO₂max").font(RunType.caption).foregroundStyle(RunStyle.secondaryText)
                Text(store.currentVO2.map { $0.formatted(.number.precision(.fractionLength(0))) } ?? "—")
                    .font(.title2.weight(.medium)).monospacedDigit()
                Text("mL/kg/min").font(RunType.caption).foregroundStyle(RunStyle.secondaryText)
                if let vo2Change {
                    Text("\(CardioRevealReading.changeLabel(vo2Change)) since last test")
                        .font(RunType.caption).foregroundStyle(vo2Change > 0 ? RunStyle.positiveText : RunStyle.secondaryText)
                }
            }
        }.foregroundStyle(RunStyle.primaryText)
    }
    private var legend: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Space.x12) { legendItems }
            VStack(alignment: .leading, spacing: Space.x8) { legendItems }
        }.font(RunType.caption).foregroundStyle(RunStyle.secondaryText)
    }
    @ViewBuilder private var legendItems: some View {
        HStack(spacing: 5) { ProgressDash().stroke(RunStyle.orange.opacity(0.55), style: StrokeStyle(lineWidth: 2, dash: [4, 3])).frame(width: 18, height: 2); Text("Estimate") }
        HStack(spacing: 5) { Circle().fill(RunStyle.orange).frame(width: 6, height: 6); Text("Measured") }
        HStack(spacing: 5) { RoundedRectangle(cornerRadius: 2).fill(RunStyle.goal.opacity(0.4)).frame(width: 12, height: 8); Text("Goal zone") }
    }
    private var testAction: some View {
        Button(action: action) {
            HStack(spacing: Space.x12) {
                Image(systemName: "figure.walk").font(.title3).foregroundStyle(RunStyle.positiveText)
                    .frame(width: 40, height: 40).background(RunStyle.goal.opacity(0.12), in: RoundedRectangle(cornerRadius: Radius.icon))
                Text(actionTitle).font(RunType.footnote).foregroundStyle(RunStyle.primaryText)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(RunStyle.secondaryText)
            }.padding(Space.x12).background(RunStyle.elevated, in: RoundedRectangle(cornerRadius: Radius.control))
                .overlay(RoundedRectangle(cornerRadius: Radius.control).strokeBorder(RunStyle.goal.opacity(0.22), lineWidth: 1))
        }.buttonStyle(.plain)
    }
}

struct ProgressDash: Shape {
    func path(in rect: CGRect) -> Path {
        Path { $0.move(to: CGPoint(x: 0, y: rect.midY)); $0.addLine(to: CGPoint(x: rect.maxX, y: rect.midY)) }
    }
}
