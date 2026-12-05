import SwiftUI

struct RecoverySignal {
    enum State: String { case ready = "Ready", easy = "Take it easy", rebuilding = "Rebuilding" }
    let state: State
    let sentence: String
    var symbol: String {
        switch state {
        case .ready: "checkmark.circle"
        case .easy: "leaf"
        case .rebuilding: "arrow.counterclockwise"
        }
    }

    static func from(plan: TrainingPlan, history: TrainingHistory) -> RecoverySignal? {
        // This is an explanation of the existing plan, not a separate readiness algorithm.
        guard !history.hasWarnings else { return nil }
        switch plan.adjustment {
        case .symptoms: return nil // Keep the explicit symptom warning, never a reassuring status.
        case .returning:
            return .init(state: .rebuilding, sentence: "Easier session after your break.")
        case .easier:
            return .init(state: .easy, sentence: "Easier session based on recent effort or recovery.")
        case .recoveryWalk:
            return .init(state: .easy, sentence: "Walk between jogging days.")
        case .starting:
            return .init(state: .easy, sentence: "Start easy for the first two weeks.")
        case .increase, .hold, nil:
            if history.vigorousRecently {
                return .init(state: .easy, sentence: "No increase after recent hard efforts.")
            }
            if !history.recoveryReported {
                return .init(state: .easy, sentence: "No increase until your next check-in.")
            }
            if history.missedRecently || !history.consistentPriorWeek {
                return .init(state: .easy, sentence: "Repeat this session to get back into a routine.")
            }
            if history.distanceAlreadyIncreased {
                return .init(state: .ready, sentence: "More distance recently. Same session today.")
            }
            if history.terrainAlreadyIncreased {
                return .init(state: .ready, sentence: "More climbing recently. Same session today.")
            }
            if history.increasedThisWeek {
                return .init(state: .ready, sentence: "Keeping this week’s increase.")
            }
            return .init(state: .ready, sentence: "Consistent workouts and good reported recovery.")
        }
    }
}

enum CardioTrend: String {
    case improving = "Moving in the right direction"
    case steady = "Holding steady"
    case breakInRoutine = "Recent break"
    var symbol: String {
        switch self {
        case .improving: "arrow.down.right"
        case .steady: "arrow.right"
        case .breakInRoutine: "pause.circle"
        }
    }

    static func from(results: [FitnessResult], profile: RunnerProfile, returning: Bool, now: Date = .now) -> CardioTrend? {
        if returning { return .breakInRoutine }
        let start = Calendar.current.date(byAdding: .day, value: -28, to: now) ?? now
        let recent = results.filter { $0.date >= start && $0.date <= now && $0.vo2max.isFinite && $0.vo2max > 0 }
            .sorted { $0.date < $1.date }
        guard let first = recent.first, let latest = recent.last,
              first.id != latest.id, !Calendar.current.isDate(first.date, inSameDayAs: latest.date),
              recent.allSatisfy({ sameMethod($0, latest) }) else { return nil }
        // Reuse the existing estimate and its visible precision, without a new trend formula.
        let before = FitnessScience.cardioAge(vo2max: first.vo2max, sex: profile.referenceSex)
        let after = FitnessScience.cardioAge(vo2max: latest.vo2max, sex: profile.referenceSex)
        guard before > 25, before < 75, after > 25, after < 75 else { return nil }
        if after.rounded() < before.rounded() { return .improving }
        if after.rounded() == before.rounded() { return .steady }
        // A higher or incomparable result is not called steady or blamed on a training break.
        return nil
    }

    private static func sameMethod(_ lhs: FitnessResult, _ rhs: FitnessResult) -> Bool {
        guard lhs.source == rhs.source else { return false }
        switch (lhs.fieldTest, rhs.fieldTest) {
        case (nil, nil): return true
        case let (left?, right?):
            return left.kind == right.kind && left.version == right.version && left.maleStudyGroup == right.maleStudyGroup
        default: return false
        }
    }
}

extension EleRunStore {
    private var signalHistory: TrainingHistory? {
        guard let configuration = todayPlan.configuration else { return nil }
        return TrainingHistory(state: state, at: .now, configuration: configuration, calendar: .current)
    }
    var recoverySignal: RecoverySignal? {
        guard let history = signalHistory else { return nil }
        return RecoverySignal.from(plan: state.activeSession?.plan ?? todayPlan, history: history)
    }
    var cardioTrend: CardioTrend? {
        guard !state.isDemo else { return nil }
        return CardioTrend.from(results: fitnessResults, profile: profile, returning: signalHistory?.returning == true)
    }
}

struct TodayRecoveryCard: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        if let signal = store.recoverySignal {
            HStack(alignment: .top, spacing: 12) {
                IconBubble(
                    symbol: signal.symbol,
                    color: signal.state == .ready ? RunStyle.positive(scheme) : RunStyle.orange,
                    fill: AnyShapeStyle(Color.white)
                )
                VStack(alignment: .leading, spacing: 5) {
                    Text(signal.state.rawValue).font(.subheadline.weight(.semibold))
                    Text(signal.sentence).font(.caption).foregroundStyle(.secondary)
                    if store.state.isDemo { Text("Sample journey").font(.caption2).foregroundStyle(.secondary) }
                }
            }.frame(maxWidth: .infinity, alignment: .leading).runCard(subdued: scheme == .dark)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("today.recovery")
        }
    }
}

struct CardioTrendLabel: View {
    @Environment(EleRunStore.self) private var store
    var body: some View {
        if let trend = store.cardioTrend {
            Label(trend.rawValue, systemImage: trend.symbol)
                .font(.caption.weight(.medium)).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                .accessibilityLabel(trend == .breakInRoutine
                    ? "Recent break in activity; this does not calculate a change in cardio age."
                    : "Cardio age estimates: \(trend.rawValue), comparing recent results from the same method.")
                .accessibilityIdentifier("today.cardioTrend")
        }
    }
}
