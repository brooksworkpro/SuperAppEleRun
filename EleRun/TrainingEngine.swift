import Foundation
import SwiftUI

/// WHO/AHA: start small, increase gradually, and return gradually after a break.
/// ACSM (Garber 2011): individualize frequency, duration and intensity to responses.
/// Walk & jog starts at the person's JogLevel pattern, jogging no more than the matching NHS
/// Couch to 5K session (Not yet is week 1), using the whole chosen session; walking fills
/// whatever isn't jogging. Walk breaks follow Couch to 5K (90 s after jogs under 90 s, 2 min
/// after jogs up to 5 min, 3 min after longer ones), shortened evenly to no less than a minute
/// when the session is too short; time left over is one walk before the cool-down. Only
/// jogging time progresses: after every two finished sessions that weren't rated Hard or Too
/// much, the next session adds jogging. No planned session jogs more than 10% above the most
/// jogging in one finished session in the past 30 days (Frandsen et al., BJSM 2025: single sessions more
/// than 10% above the longest in 30 days were linked to more overuse injuries; week-to-week
/// changes weren't). Jogging time stands in for the study's distance. It is an observational
/// guide, not a guarantee; a weekly 10% rule didn't reduce injuries in novices (Buist 2008).
/// A practical app rule, not a research finding, keeps the last step finishable: no single
/// jog is planned longer than 1.5 times the longest single jog finished in the past 30 days;
/// past that, 1-minute walks split the jogging.
/// Ordinary life (a moved or missed session, an extra workout, a schedule change) never
/// resets progress. See ResearchSources; no HR/VO2/fitness score is computed.
/// Cardio-age phases (CardioPlanner): Build is this progression until a 20-minute base;
/// Raise and Keep make one session a week (two after a plateau) an NTNU 4×4 interval session
/// (Helgerud 2007). Interval sessions never become the progression base; ratings, easing,
/// breaks, warning symptoms and the 10% cap apply to them too.
enum TrainingEngine {
    /// Rules version saved with each plan (TrainingPlan.progressionRules).
    static let progressionRules = 2
    /// Most jogging in a planned session, relative to the most in one recent finished session.
    static let sessionCeiling = 1.10
    /// Longest single jog in a planned session, relative to the longest single jog finished in
    /// the past 30 days. A practical rule to keep the last step finishable, not a research finding.
    static let longestJogCeiling = 1.5
    /// More distance or climbing than this, week over week, holds progression.
    static let volumeHoldRatio = 1.10
    /// Share of the current dose kept by an eased or returning session.
    static let stepBackShare = 0.90
    /// Shortest walk break inside a walk-and-jog session.
    static let minimumWalkBreak = 60.0
    /// Most jogs in one session; extra time is walking.
    static let maximumBlocks = 8
    private static let bookends = 600.0
    private struct Dose: Equatable {
        var main: Double
        var jog: Double
        /// Jogs in the main block; they get fewer and longer as jogging grows.
        var blocks: Int
        /// Set when jogging is split by 1-minute walks into jogs of at most this length.
        var split: Double?
    }

    /// The Couch to 5K walk after a jog: 90 seconds after jogs under 90 seconds, 2 minutes
    /// after jogs from 90 seconds up to 5 minutes, 3 minutes after jogs of 5 minutes or more.
    static func walkBreak(after jog: Double) -> Double {
        jog < 90 ? 90 : jog < 300 ? 120 : 180
    }

    static func plan(state: SavedState, at requestedDate: Date, kind: WorkoutKind? = nil,
                     cardio: CardioStatus? = nil) -> TrainingPlan {
        let calendar = Calendar.current
        // Future cards are previews of today's evidence, not assumed future completions.
        let now = Date()
        let date = calendar.isDate(requestedDate, inSameDayAs: now) ? now : min(requestedDate, now)
        let preferences = state.preferences ?? RunnerPreferences()
        let chosenKind = kind ?? preferences.preferredWorkout ?? .walkRun
        let minutes = min(60, max(20, state.profile.sessionMinutes ?? 20))
        let days = Array(Set((state.profile.runDays ?? [2, 4, 6]).filter { (1...7).contains($0) })).sorted()
        let config = TrainingConfiguration(kind: chosenKind, minutes: minutes, days: days)
        let history = TrainingHistory(state: state, at: date, configuration: config, calendar: calendar)
        let targetMain = Double(minutes * 60) - bookends
        let starter = chosenKind == .walk ? Dose(main: targetMain, jog: 0, blocks: 0)
            : starter(preferences.startingJog?.level ?? .notYet, main: targetMain)
        let last = history.lastPlan
        let base = last.map { carried($0, kind: chosenKind, targetMain: targetMain) } ?? starter
        let decision = decide(history, base: base, starter: starter, targetMain: targetMain, hasBase: last != nil)
        var dose = decision.0
        var cap: Double?
        if chosenKind == .walkRun, let most = history.mostRecentJog {
            // Every planned session, not only a step up, stays within the per-session guide.
            let limit = floor(most * sessionCeiling)
            cap = limit
            dose.jog = min(dose.jog, limit)
        }
        dose = settled(dose, cap: cap)
        var longest = Double.infinity
        if chosenKind == .walkRun, let reference = history.longestRecentJog {
            // Practical rule for every planned session: no single jog longer than 1.5 times the
            // longest one finished in the past 30 days (whole five seconds).
            longest = max(minimumWalkBreak, floor(reference * longestJogCeiling / 5) * 5)
            dose = withinLongest(dose, limit: longest)
        }
        // An unchanged session keeps its saved intervals exactly.
        let phases = last.flatMap { plan in
            dose == base && plan.mainSeconds > 0 && fullMain(plan) == dose.main && plan.jogSeconds == dose.jog
                && longestJog(plan.phases) <= longest ? plan.phases : nil
        } ?? phases(dose)
        let jogs = phases.contains { $0.resolvedKind == .jog }
        // A step held to the same jogging by the longest-jog rule still lengthens the jogs.
        let reason = decision.1 == .increase && jogs && dose.jog <= base.jog
            ? "Longer jogs based on recent workouts." : decision.2
        let cardioPhase = CardioPlanner.phase(history, kind: chosenKind, targetMain: targetMain,
                                              cardio: cardio ?? CardioStatus(state: state, at: date))
        if let interval = intervalPlan(state: state, requested: requestedDate, now: date, history: history,
                                       phase: cardioPhase, decision: decision.1, kind: chosenKind,
                                       targetMain: targetMain, cap: cap, config: config) {
            return interval
        }
        return TrainingPlan(stage: jogs ? 1 : 0,
                            title: jogs ? "Walk & jog" : "Easy walk",
                            reason: reason, phases: phases, configuration: config, adjustment: decision.1,
                            progressionRules: progressionRules, cardioPhase: cardioPhase.phase)
    }

    /// The requested day's interval session, when the phase, safety answers, today's evidence
    /// and the week's placement all allow one. Otherwise the regular session stands, and the
    /// interval session moves to the next scheduled day that allows it.
    private static func intervalPlan(state: SavedState, requested: Date, now: Date, history: TrainingHistory,
                                     phase: CardioPlanner.Phase, decision: TrainingAdjustment, kind: WorkoutKind,
                                     targetMain: Double, cap: Double?, config: TrainingConfiguration) -> TrainingPlan? {
        // A concern in the health questions stops interval sessions until answered again.
        guard state.preferences?.intervalScreening?.concern != true,
              !history.hasWarnings, !history.lastHard, !history.repeatedHard,
              ![.returning, .easier, .symptoms, .recoveryWalk].contains(decision),
              // Hard efforts need a recent finished session to cap the jogging against.
              kind == .walk || cap != nil else { return nil }
        let weekly = CardioPlanner.weeklyIntervals(state, history: history, phase: phase)
        let calendar = Calendar.current
        let savedToday = history.workouts.contains {
            calendar.isDate($0.date, inSameDayAs: now) && $0.training?.plan != nil
        }
        guard CardioPlanner.isIntervalDay(requested, now: now, runDays: Set(config.days), weekly: weekly,
                                          history: history, savedToday: savedToday),
              let phases = CardioPlanner.intervalPhases(kind: kind, main: targetMain, jogCap: cap) else { return nil }
        let week = CardioPlanner.mondayWeek(containing: max(requested, now), calendar: calendar)
        let earlier = CardioPlanner.intervalSessions(history).contains { week.contains($0.date) }
        let reason = weekly > 1 && earlier ? "Second interval session this week."
            : weekly > 1 ? "Interval session: two this week." : "Interval session: one a week."
        return TrainingPlan(stage: kind == .walkRun ? 1 : 0, title: kind == .walkRun ? "Walk & jog" : "Easy walk",
                            reason: reason, phases: phases, configuration: config, adjustment: .hold,
                            progressionRules: progressionRules, cardioPhase: phase.phase)
    }

    /// The current cardio-age phase for display: its base, weekly interval sessions, and
    /// whether a readiness answer has stopped interval sessions.
    static func outlook(state: SavedState, kind: WorkoutKind? = nil, cardio: CardioStatus? = nil) -> CardioOutlook {
        let preferences = state.preferences ?? RunnerPreferences()
        let chosenKind = kind ?? preferences.preferredWorkout ?? .walkRun
        let minutes = min(60, max(20, state.profile.sessionMinutes ?? 20))
        let days = Array(Set((state.profile.runDays ?? [2, 4, 6]).filter { (1...7).contains($0) })).sorted()
        let config = TrainingConfiguration(kind: chosenKind, minutes: minutes, days: days)
        let history = TrainingHistory(state: state, at: .now, configuration: config, calendar: .current)
        let targetMain = Double(minutes * 60) - bookends
        let phase = CardioPlanner.phase(history, kind: chosenKind, targetMain: targetMain,
                                        cardio: cardio ?? CardioStatus(state: state))
        let weekly = CardioPlanner.weekly(state, history: history, phase: phase)
        return CardioOutlook(phase: phase.phase, kind: chosenKind,
                             baseMinutes: Int((min(CardioPlanner.baseSeconds, targetMain) / 60).rounded()),
                             weekly: weekly.count, plateau: weekly.plateau, comfortable: weekly.comfortable,
                             runDays: weekly.runDays, intervalsOff: preferences.intervalScreening?.concern == true)
    }

    static func hasWarningSymptoms(state: SavedState, at date: Date) -> Bool {
        guard let check = state.checkIns.filter({ $0.date <= date }).max(by: { $0.date < $1.date }) else { return false }
        // A warning does not disappear just because a new calendar week starts.
        return check.warningSymptoms || check.chestPain == true || check.dizziness == true || check.movementPain == true
    }

    private static func decide(_ history: TrainingHistory, base: Dose, starter: Dose,
                               targetMain: Double, hasBase: Bool) -> (Dose, TrainingAdjustment, String) {
        let jogging = history.configuration.kind == .walkRun
        if history.hasWarnings {
            // Starting/resuming is blocked separately. Do not silently change the chosen type.
            return (base, .symptoms,
                    "Your check-in includes warning symptoms. Hold off on exercise and seek medical advice.")
        }
        if hasBase, history.returning {
            // One step back from the current dose, never all the way to the starter. A new
            // starting level already says where to begin.
            return (steppedBack(base, keeping: starter), .returning, "Easier session after your break.")
        }
        // Eased sessions are one-offs: they never become the base for later plans.
        if history.poorRecovery {
            return (eased(base), .easier, "A little shorter today, based on your check-in.")
        }
        if history.lastTooMuch {
            return (eased(base), .easier, "A little easier after your last session.")
        }
        if history.lastIncomplete {
            return (eased(base), .easier, "A little shorter after your last unfinished session.")
        }
        if !hasBase {
            return (base, .starting, jogging ? "Your starting point, from how long you can jog now."
                                             : "An easy walk for your whole session.")
        }
        if history.lastHard || history.repeatedHard {
            return (base, .hold, "Same session today. Your last session felt hard.")
        }
        // Walking fills the whole session; only jogging grows (or a shorter session regains its length).
        let room = jogging ? base.jog < targetMain : base.main < targetMain
        guard room else { return (base, .hold, "Repeat your current session.") }
        if history.distanceAlreadyIncreased {
            return (base, .hold, "More distance recently. Same time and jog intervals today.")
        }
        if history.terrainAlreadyIncreased {
            return (base, .hold, "More climbing recently. Same time and jog intervals today.")
        }
        let finished = history.comfortableAtDose
        if finished < TrainingHistory.sessionsPerStep {
            let what = jogging ? "jogging" : "time"
            return (base, .hold, finished == 0 ? "Same session today. Two finished sessions add \(what)."
                                               : "Same session today. One more finished session adds \(what).")
        }
        guard jogging else {
            return (Dose(main: targetMain, jog: 0, blocks: 0), .increase, "More time based on recent workouts.")
        }
        let reference = history.mostRecentJog ?? base.jog
        var jog = min(targetMain, floor(reference * sessionCeiling))
        var blocks = max(1, base.blocks)
        if targetMain - jog >= minimumWalkBreak {
            // Past half the main block, jogs get fewer and longer (8 down to 2 at 80%), one
            // fewer per step so no single jog jumps far beyond the last.
            let share = jog / targetMain
            if share > 0.5 {
                let curve = max(2, Int((8 - (share - 0.5) / 0.3 * 6).rounded(.down)))
                if curve < blocks { blocks = max(curve, blocks - 1) }
            }
            // Walks go only between jogs, each at least a minute.
            blocks = max(1, min(blocks, maximumBlocks, Int((targetMain - jog) / minimumWalkBreak) + 1))
            // Whole five-second jogs keep every interval in a session the same length.
            let unit = Double(5 * blocks)
            jog = floor(jog / unit) * unit
        }
        guard jog > base.jog else { return (base, .hold, "Repeat your current session.") }
        return (Dose(main: targetMain, jog: jog, blocks: blocks), .increase, "More jogging based on recent workouts.")
    }

    /// The answer's Couch to 5K session fitted to the session time (see fitted), walking
    /// filling the rest. A higher answer never starts with less jogging than a lower one: when
    /// its longer jogs fit worse, it starts at that lower answer's pattern.
    private static func starter(_ level: JogLevel, main: Double) -> Dose {
        var best = fitted(.notYet, main: main)
        for lower in JogLevel.allCases.prefix(while: { $0 != level }) + [level] {
            let dose = fitted(lower, main: main)
            if dose.jog >= best.jog { best = dose }
        }
        return best
    }

    /// All of the answer's Couch to 5K jogs when they fit with walks of at least a minute
    /// between them (phases shortens the walks evenly); a session too short even for that gets
    /// as many jogs as fit with full Couch to 5K walks. A pattern as long as the session
    /// becomes one continuous jog, up to the level's limit; walking follows a shorter one.
    private static func fitted(_ level: JogLevel, main: Double) -> Dose {
        guard let jog = level.jogLength, jog + minimumWalkBreak <= main else {
            return Dose(main: main, jog: min(main, level.startingJogLimit), blocks: 1)
        }
        let all = max(1, min(maximumBlocks, Int(level.startingJogLimit / jog)))
        var blocks = all
        if Double(all) * jog + Double(all - 1) * minimumWalkBreak > main {
            let walk = walkBreak(after: jog)
            blocks = max(1, min(all, Int((main + walk) / (jog + walk))))
        }
        return Dose(main: main, jog: Double(blocks) * jog, blocks: blocks)
    }

    /// The latest full plan of this type, fitted to the current session length. Plans that
    /// used the whole session follow it to the new length; a shorter one (from the earlier
    /// introduction, or a walk after a break) keeps its length until the next step.
    private static func carried(_ plan: TrainingPlan, kind: WorkoutKind, targetMain: Double) -> Dose {
        let whole = plan.configuration.map { plan.totalSeconds >= Double($0.minutes * 60) - 0.5 } ?? false
        let main = whole ? targetMain : min(targetMain, max(60, plan.mainSeconds))
        guard kind == .walkRun else { return Dose(main: main, jog: 0, blocks: 0) }
        let jogs = plan.phases.dropFirst().dropLast().filter { $0.resolvedKind == .jog }.count
        return Dose(main: main, jog: min(main, plan.jogSeconds), blocks: max(1, jogs))
    }

    /// Main block of a plan as the session length saw it: a short walk folded into the
    /// cool-down still belongs to it.
    private static func fullMain(_ plan: TrainingPlan) -> Double {
        plan.totalSeconds - bookends
    }

    /// Less than a minute of walking left becomes jogging when that stays within the cap;
    /// otherwise it joins the cool-down walk, so the session keeps its length.
    private static func settled(_ dose: Dose, cap: Double?) -> Dose {
        var dose = dose
        dose.jog = max(0, min(dose.main, dose.jog))
        if dose.jog > 0, dose.main - dose.jog < minimumWalkBreak, cap.map({ dose.main <= $0 }) != false {
            dose.jog = dose.main
        }
        return dose
    }

    /// Keeps every jog within `limit`. Jogs get fewer and longer only as far as that allows,
    /// keeping Couch to 5K walks. When even the most jogs that fit would leave one too long
    /// (the last steps to one continuous jog), jogs of `limit` are split by 1-minute walks and
    /// the rest is jogged last: 25 + 10 minutes rather than 35 nonstop. A minute of walking
    /// comes out of the jogging, so the session keeps its length.
    private static func withinLongest(_ dose: Dose, limit: Double) -> Dose {
        func fits(_ dose: Dose) -> Bool { longestJog(phases(dose)) <= limit }
        guard dose.jog > 0, !fits(dose) else { return dose }
        let most = min(maximumBlocks, Int(dose.jog / 60), Int((dose.main - dose.jog) / minimumWalkBreak) + 1)
        for blocks in stride(from: dose.blocks + 1, through: most, by: 1) {
            // Whole five-second jogs keep every interval in a session the same length.
            let unit = Double(5 * blocks)
            let more = Dose(main: dose.main, jog: floor(dose.jog / unit) * unit, blocks: blocks)
            if fits(more) { return more }
        }
        // The most jogging that fits in jogs of at most `limit` with 1-minute walks between;
        // the fewest jogs when two ways carry the same.
        var best = Dose(main: dose.main, jog: min(dose.jog, limit), blocks: 1)
        for pieces in 2...maximumBlocks {
            let jog = min(dose.jog, limit * Double(pieces), dose.main - minimumWalkBreak * Double(pieces - 1))
            let split = Dose(main: dose.main, jog: jog, blocks: pieces, split: limit)
            if jog > best.jog, jog >= minimumWalkBreak * Double(pieces), fits(split) { best = split }
        }
        // Jogs that come out equal keep the usual Couch to 5K walks between them.
        let even = Dose(main: best.main, jog: best.jog, blocks: best.blocks)
        return best.split != nil && longestJog(phases(even)) == longestJog(phases(best)) ? even : best
    }

    private static func longestJog(_ phases: [WorkoutPhase]) -> Double {
        phases.filter { $0.resolvedKind == .jog }.map(\.seconds).max() ?? 0
    }

    /// Today only: at most 10% less main time and jogging than the current dose.
    private static func eased(_ base: Dose) -> Dose {
        let main = max(60, (base.main * stepBackShare).rounded(.up))
        let jog = base.jog > 0 ? max(1, min(main, (base.jog * stepBackShare).rounded(.up))) : 0
        return Dose(main: main, jog: jog, blocks: base.blocks)
    }

    /// After a real break: 10% less jogging (never below the starting pattern), or 10% less
    /// walking for Easy walk.
    private static func steppedBack(_ base: Dose, keeping starter: Dose) -> Dose {
        if base.jog > 0 {
            let jog = max((base.jog * stepBackShare).rounded(.up), min(base.jog, starter.jog))
            return Dose(main: base.main, jog: min(base.main, jog), blocks: base.blocks)
        }
        return Dose(main: max(60, (base.main * stepBackShare).rounded(.up)), jog: 0, blocks: 0)
    }

    private static func phases(_ dose: Dose) -> [WorkoutPhase] {
        let main = max(60, floor(dose.main))
        let jog = max(0, min(main, floor(dose.jog)))
        var result = [WorkoutPhase(id: 0, title: "Warm up", seconds: 300,
                                   cue: "Walk gently. Let your breathing find its rhythm.", kind: .warmUp)]
        func add(_ title: String, _ seconds: Double, _ cue: String, _ kind: PhaseKind) {
            if seconds > 0 {
                result.append(WorkoutPhase(id: result.count, title: title, seconds: seconds, cue: cue, kind: kind))
            }
        }
        var coolDown = 300.0
        if let limit = dose.split, jog > limit, dose.blocks > 1 {
            // Jogs as long as allowed, split by 1-minute walks; the rest, at least a minute,
            // is jogged last.
            let pieces = dose.blocks
            let long = min(limit, floor((jog - minimumWalkBreak) / Double(pieces - 1) / 5) * 5)
            for piece in 0..<pieces {
                let last = piece == pieces - 1
                add("Easy jog", last ? jog - long * Double(pieces - 1) : long,
                    "Short steps, relaxed shoulders. Keep enough breath for a conversation.", .jog)
                if !last { add("Walk", minimumWalkBreak, "Recover at your own pace. Walking is part of the plan.", .walk) }
            }
            let leftover = main - jog - minimumWalkBreak * Double(pieces - 1)
            if leftover >= minimumWalkBreak {
                add("Walk", leftover, "Recover at your own pace. Walking is part of the plan.", .walk)
            } else {
                coolDown += max(0, leftover)
            }
        } else if jog == 0 {
            add("Easy walk", main, "Choose a comfortable pace. You should still be able to talk.", .walk)
        } else if jog == main {
            add("Easy jog", main, "Keep enough breath for a conversation. You can walk whenever you need to.", .jog)
        } else if main - jog < minimumWalkBreak {
            // One continuous jog; the few seconds of walking left join the cool-down.
            add("Easy jog", jog, "Keep enough breath for a conversation. You can walk whenever you need to.", .jog)
            coolDown += main - jog
        } else {
            // Partition a time budget only. No pace, intensity or fitness is inferred.
            // Jogs and walk breaks each last at least a minute.
            let walkTotal = main - jog
            let rounds = max(1, min(dose.blocks, maximumBlocks, Int(jog / 60), Int(walkTotal / minimumWalkBreak) + 1))
            let run = floor(jog / Double(rounds))
            // The Couch to 5K walk after each jog; a session too short for those walks shortens
            // them evenly (whole five seconds), never below a minute.
            let walk = rounds > 1
                ? max(minimumWalkBreak, min(walkBreak(after: run), floor(walkTotal / Double(rounds - 1) / 5) * 5)) : 0
            for round in 0..<rounds {
                let last = round == rounds - 1
                // Any leftover seconds go to the final jog.
                add("Easy jog", last ? jog - run * Double(rounds - 1) : run,
                    "Short steps, relaxed shoulders. Keep enough breath for a conversation.", .jog)
                if !last { add("Walk", walk, "Recover at your own pace. Walking is part of the plan.", .walk) }
            }
            // Walking left over is one walk before the cool-down; under a minute joins the cool-down.
            let leftover = walkTotal - walk * Double(rounds - 1)
            if leftover >= minimumWalkBreak {
                add("Walk", leftover, "Recover at your own pace. Walking is part of the plan.", .walk)
            } else {
                coolDown += leftover
            }
        }
        add("Cool down", coolDown, "Slow your steps gradually and let your breathing settle.", .coolDown)
        return result
    }
}

extension EleRunStore {
    var todayPlan: TrainingPlan { state.activeSession?.plan ?? trainingPlan(at: .now) }
    var workoutOptions: WorkoutOptions { preferences.workoutOptions ?? WorkoutOptions() }
    func trainingPlan(at date: Date, kind: WorkoutKind? = nil) -> TrainingPlan {
        TrainingEngine.plan(state: state, at: date, kind: kind, cardio: cardioStatus)
    }
    /// The latest cardio age (Apple Health readings included), real age and chosen goal.
    var cardioStatus: CardioStatus {
        CardioStatus(cardioAge: cardioAge, realAge: profile.age, chosenGoal: preferences.cardioGoal)
    }
    var cardioGoals: CardioGoals? { cardioStatus.goals }
    var cardioOutlook: CardioOutlook { TrainingEngine.outlook(state: state, cardio: cardioStatus) }
    /// Guided fitness checks, each compared with the previous check of the same method.
    var fitnessReviews: [FitnessCheckReview] { FitnessChecks.reviews(state) }
    /// Nil follows the person's age.
    func setCardioGoal(_ goal: Int?) {
        var preferences = preferences
        preferences.cardioGoal = goal.map(CardioGoals.clamped)
        setPreferences(preferences)
    }
}
