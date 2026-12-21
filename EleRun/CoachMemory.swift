import Foundation

/// Read-only context from the previous sessions. No extra copy of the runner's
/// history, no sensor inference, and no influence on the prescribed workout.
struct CoachMemory: Equatable {
    enum Approach: Equatable { case familiar, returning, easeBack, steady }
    var approach = Approach.familiar
    var reminder: String?
    private(set) var previousJogs: Int?

    /// A complete opening line replaces the ordinary warm-up. Never splice a
    /// count into existing audio, or let it compete with a short first phase.
    static let openingNames = ["opening_easeBack"] + (1...8).map { "opening_jogs\($0)" }

    func opening(options: WorkoutOptions, first: WorkoutPhase?, remaining: Double) -> String? {
        guard options.voice, options.chatty, options.focus == .adaptive,
              first?.resolvedKind == .warmUp, first?.isHard == false,
              remaining >= 35 else { return nil }
        switch approach {
        case .returning: return "moment_returning"
        case .easeBack: return "opening_easeBack"
        case .steady:
            guard let count = previousJogs, (1...8).contains(count) else { return nil }
            return "opening_jogs\(count)"
        case .familiar: return nil
        }
    }

    init() {}

    init(plan: TrainingPlan, history: [WorkoutRecord], before date: Date,
         isDemo: Bool, calendar: Calendar = .current) {
        guard !isDemo, plan.adjustment != .symptoms, !plan.phases.isEmpty else { return }
        let past = history.filter { $0.date < date && $0.seconds > 0 && $0.seconds <= 86_400 }
        // Compare local dates, just as TrainingHistory does, even across a clock change.
        let today = calendar.startOfDay(for: date)
        guard let recent = calendar.date(byAdding: .day, value: 1 - TrainingHistory.breakDays, to: today),
              let comparable = calendar.date(byAdding: .day, value: 1 - TrainingHistory.typeBreakDays, to: today) else { return }
        if let latest = past.max(by: { $0.date < $1.date }), latest.date < recent {
            approach = .returning
            reminder = "Welcome back. Start with an easy walk and settle into your own rhythm."
            return
        }
        // A different plan in between should not erase the last attempt.
        // A more recent hard session still takes priority for spoken cues.
        var latest: (date: Date, hard: Bool)?
        var match: (date: Date, recap: TrainingRecap)?
        for record in past where record.date >= comparable {
            guard let saved = record.training?.plan, saved.isInterval == plan.isInterval,
                  saved.workoutKind == plan.workoutKind,
                  let recap = TrainingRecap(record) else { continue }
            if record.date > (latest?.date ?? .distantPast) {
                let feeling = record.training?.feeling
                latest = (record.date, feeling == .hard || feeling == .tooMuch)
            }
            if record.date > (match?.date ?? .distantPast), plan.matchesSteps(of: recap.plan) {
                match = (record.date, recap)
            }
        }
        if latest?.hard == true || (match?.recap.fraction ?? 1) < 1 {
            approach = .easeBack
        } else if match != nil {
            approach = .steady
        }
        guard let recap = match?.recap else { return }
        if approach == .steady, !plan.isInterval, plan.jogSeconds > 0,
           plan.adjustment != .returning, plan.adjustment != .easier, plan.adjustment != .recoveryWalk,
           recap.completed == recap.total, recap.total > 0 {
            previousJogs = recap.completed
        }
        if recap.workSeconds == 0, recap.timeline.steps.allSatisfy({ $0.phase.resolvedKind == .warmUp }) {
            reminder = "Last time on this plan, you recorded \(WorkoutRecord.clock(recap.timeline.duration)) of warm-up."
        } else if recap.total > 1 {
            reminder = "Last time on this plan, you finished \(recap.completed) of \(recap.total) \(recap.focus)."
        } else if recap.total == 1, recap.workSeconds >= 1 {
            reminder = "Last time on this plan, you recorded \(WorkoutRecord.clock(recap.workSeconds)) in the main block."
        }
    }

    /// Preserve explicit focus, terrain and phase priorities. These are choices
    /// among the runner's own offline recordings, never additional speech.
    func cues(focus: CoachFocus, phase: WorkoutPhase, adjustment: TrainingAdjustment?,
              mode: RecordingMode, uphill: Bool, recovering: Bool) -> [CoachCue] {
        let standard = focus.cues(for: phase, adjustment: adjustment, mode: mode, uphill: uphill, recovering: recovering)
        guard focus == .adaptive, !phase.isHard, !recovering, !(uphill && mode == .outdoor),
              phase.resolvedKind == .walk || phase.resolvedKind == .jog,
              adjustment != .recoveryWalk, adjustment != .easier, adjustment != .symptoms,
              adjustment != .returning else { return standard }
        switch approach {
        case .returning, .easeBack: return [.easyReminder, .formBreath, .talkTest]
        case .steady: return [.encourage4, .formArms, .formPosture, .formLook]
        case .familiar: return standard
        }
    }
}

extension TrainingPlan {
    /// Names, old phase IDs and a repeated plan's new reason can all differ.
    func matchesSteps(of other: TrainingPlan) -> Bool {
        phases.count == other.phases.count && zip(phases, other.phases).allSatisfy {
            $0.resolvedKind == $1.resolvedKind && $0.isHard == $1.isHard && $0.seconds == $1.seconds
        }
    }
}

/// One fact for a saved climb. Compare only earlier records and describe the
/// timed instruction, since the phone cannot verify a runner's actual gait.
struct ClimbHighlight: Equatable {
    let title: String
    let detail: String
    let symbol: String
    var moment: CoachMoment? = nil

    static func earned(_ workout: WorkoutRecord, recap: TrainingRecap,
                       history: [WorkoutRecord], isDemo: Bool) -> Self? {
        guard !isDemo, workout.date <= .now, recap.timeline.duration >= 1 else { return nil }
        let earlier = history.filter { $0.id != workout.id && $0.date < workout.date }
        if let km = originalGPS(workout) {
            // An older entry with a missing route, an edit or a recording gap
            // can still rule out a first. Be conservative in either direction.
            let previous = earlier.reduce(0.0) {
                max($0, $1.completedDistanceKM ?? 0, $1.capture?.recordedDistanceKM ?? 0)
            }
            for (threshold, label) in [(5.0, "5K"), (1.609344, "mile")] where km >= threshold && previous < threshold {
                return Self(title: "First recorded \(label)", detail: "Your first saved GPS session to cover at least \(label == "5K" ? "5 km" : "one mile").",
                            symbol: "flag.checkered", moment: label == "5K" ? .fiveK : .mile)
            }
        }
        let current = longestJog(recap)
        var best = 0
        var match: (date: Date, recap: TrainingRecap)?
        for record in earlier {
            guard let last = TrainingRecap(record) else { continue }
            best = max(best, longestJog(last))
            if recap.plan.matchesSteps(of: last.plan), record.date > (match?.date ?? .distantPast) {
                match = (record.date, last)
            }
        }
        if current > best {
            let clock = WorkoutRecord.clock(Double(current))
            let detail = best == 0 ? "You finished a full \(clock) jog interval." :
                "\(clock) in a completed jog interval, up from \(WorkoutRecord.clock(Double(best)))."
            return Self(title: best == 0 ? "First full jog interval" : "Longest jog interval",
                        detail: detail, symbol: "figure.run", moment: best == 0 ? .firstJog : .record)
        }
        if let previous = match?.recap, recap.total > 1, recap.completed > previous.completed {
            return Self(title: "More intervals finished",
                        detail: "You finished \(recap.completed) of \(recap.total) \(recap.focus). Last time on this plan, you finished \(previous.completed).",
                        symbol: "chart.line.uptrend.xyaxis")
        }
        return nil
    }

    private static func originalGPS(_ workout: WorkoutRecord) -> Double? {
        guard let capture = workout.capture, capture.mode == .outdoor, capture.gaps == 0, capture.routePointCount > 1,
              workout.distanceWasEdited != true, let recorded = capture.recordedSeconds,
              recorded > 0, recorded <= 86_400, abs(workout.seconds - recorded) < 1,
              capture.distanceMeters / recorded < 8, let distance = capture.recordedDistanceKM,
              abs((workout.completedDistanceKM ?? 0) - distance) <= 0.001 else { return nil }
        return distance
    }

    private static func longestJog(_ recap: TrainingRecap) -> Int {
        recap.timeline.steps.filter {
            $0.phase.resolvedKind == .jog && $0.duration + 0.0001 >= $0.phase.seconds
        }.map { Int($0.phase.seconds.rounded(.down)) }.max() ?? 0
    }
}
