import Foundation
import SwiftUI

/// WHO/AHA: start small, increase gradually, and return gradually after a break.
/// ACSM (Garber 2011): individualize frequency, duration and intensity to responses.
/// NHS C25K supplies the beginner 60-second jog / 90-second walk example.
/// 1.10 is the owner's requested planning ceiling, NOT a validated safety formula.
/// Finished sessions drive progression; ratings and check-ins only adjust it. Ordinary
/// life (a moved or missed session, an extra workout, a schedule change) never resets it.
/// See ResearchSources and the in-app evidence notes; no HR/VO2/fitness score is computed.
enum TrainingEngine {
    static let weeklyCeiling = 1.10
    /// Share of the current dose kept by an eased or returning session.
    static let stepBackShare = 0.90
    /// Shortest walk break inside a walk-and-jog session.
    static let minimumWalkBreak = 60.0
    private static let bookends = 600.0
    private struct Dose {
        var main: Double
        var jog: Double
    }

    static func plan(state: SavedState, at requestedDate: Date, kind: WorkoutKind? = nil) -> TrainingPlan {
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
        // Leave five minutes of room below the chosen upper limit before building duration.
        let startingMain = max(300, targetMain - 300)
        let rounds = min(8, Int(startingMain / 150))
        let starter = Dose(main: startingMain, jog: chosenKind == .walk ? 0 : Double(rounds * 60))
        // The latest full plan of this type carries over, fitted to the current session length.
        let last = history.lastPlan
        let main = min(targetMain, max(60, last?.mainSeconds ?? starter.main))
        let base = Dose(main: main,
                        jog: chosenKind == .walk ? 0 : min(main, last?.jogSeconds ?? starter.jog))
        let decision = decide(history, base: base, starter: starter, targetMain: targetMain)
        let phases = phases(main: decision.0.main, jog: decision.0.jog)
        return TrainingPlan(stage: decision.0.jog > 0 ? 1 : 0,
                            title: decision.0.jog > 0 ? "Walk & jog" : "Easy walk",
                            reason: decision.2, phases: phases, configuration: config, adjustment: decision.1)
    }

    static func hasWarningSymptoms(state: SavedState, at date: Date) -> Bool {
        guard let check = state.checkIns.filter({ $0.date <= date }).max(by: { $0.date < $1.date }) else { return false }
        // A warning does not disappear just because a new calendar week starts.
        return check.warningSymptoms || check.chestPain == true || check.dizziness == true || check.movementPain == true
    }

    private static func decide(_ history: TrainingHistory, base: Dose, starter: Dose,
                               targetMain: Double) -> (Dose, TrainingAdjustment, String) {
        if history.hasWarnings {
            // Starting/resuming is blocked separately. Do not silently change the chosen type.
            return (base, .symptoms,
                    "Your check-in includes warning symptoms. Hold off on exercise and seek medical advice.")
        }
        if history.returning {
            // One step back from the current dose, never all the way to the starter.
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
        if history.introducing {
            return (base, .starting,
                    "Start easy for the first two weeks.")
        }
        if history.lastHard || history.repeatedHard {
            return (base, .hold, "Same session today. Your last session felt hard.")
        }
        if history.increasedThisWeek {
            return (base, .hold, "Keeping this week’s increase.")
        }
        if !history.consistentPriorWeek {
            return (base, .hold, "Same session today. Finish a full week of sessions to move up.")
        }
        if history.distanceAlreadyIncreased {
            return (base, .hold, "More distance recently. Same time and jog intervals today.")
        }
        if history.terrainAlreadyIncreased {
            return (base, .hold, "More climbing recently. Same time and jog intervals today.")
        }
        let days = Double(max(1, history.configuration.days.count))
        let weeklyTime = history.priorWeek.reduce(0) { $0 + $1.seconds }
        let mainCeiling = max(0, floor(weeklyTime * weeklyCeiling / days) - bookends)
        if base.main < targetMain {
            // Change duration alone, at most once per completed training week.
            let main = min(targetMain, mainCeiling, floor((base.main + bookends) * weeklyCeiling) - bookends)
            if main > base.main {
                return (Dose(main: main, jog: min(base.jog, main)), .increase,
                        "More time based on recent workouts.")
            }
        } else if history.configuration.kind == .walkRun {
            let weeklyJog = history.priorWeek.reduce(0) { $0 + history.jogSeconds($1) }
            let jog = min(base.main, floor(base.jog * weeklyCeiling), floor(weeklyJog * weeklyCeiling / days))
            if jog > base.jog && mainCeiling >= base.main {
                return (Dose(main: base.main, jog: jog), .increase,
                        "More jogging based on recent workouts.")
            }
        }
        return (base, .hold, "Repeat your current session.")
    }

    /// Today only: at most 10% less main time and jogging than the current dose.
    private static func eased(_ base: Dose) -> Dose {
        let main = max(60, (base.main * stepBackShare).rounded(.up))
        let jog = base.jog > 0 ? max(1, min(main, (base.jog * stepBackShare).rounded(.up))) : 0
        return Dose(main: main, jog: jog)
    }

    /// After a real break: at most 10% less jogging (or walking), never below the starter dose.
    private static func steppedBack(_ base: Dose, keeping starter: Dose) -> Dose {
        if base.jog > 0 {
            let jog = max((base.jog * stepBackShare).rounded(.up), min(base.jog, starter.jog))
            return Dose(main: base.main, jog: min(base.main, jog))
        }
        let main = max((base.main * stepBackShare).rounded(.up), min(base.main, starter.main))
        return Dose(main: max(60, main), jog: 0)
    }

    private static func phases(main: Double, jog: Double) -> [WorkoutPhase] {
        let main = max(60, floor(main))
        var jog = max(0, min(main, floor(jog)))
        // Never leave a walk break shorter than a minute: the last bit becomes jogging.
        if jog > 0, main - jog < minimumWalkBreak { jog = main }
        var result = [WorkoutPhase(id: 0, title: "Warm up", seconds: 300,
                                   cue: "Walk gently. Let your breathing find its rhythm.", kind: .warmUp)]
        func add(_ title: String, _ seconds: Double, _ cue: String, _ kind: PhaseKind) {
            if seconds > 0 {
                result.append(WorkoutPhase(id: result.count, title: title, seconds: seconds, cue: cue, kind: kind))
            }
        }
        if jog == 0 {
            add("Easy walk", main, "Choose a comfortable pace. You should still be able to talk.", .walk)
        } else if jog == main {
            add("Easy jog", main, "Keep enough breath for a conversation. You can walk whenever you need to.", .jog)
        } else {
            // Partition a time budget only. No pace, intensity or fitness is inferred.
            // Every walk break lasts at least a minute, and as jogging passes half the main
            // block the jogs get steadily fewer and longer (8 blocks down to 2 at 80%).
            let walkTotal = main - jog
            var rounds = min(8, max(1, Int(jog / 60)), max(1, Int(walkTotal / minimumWalkBreak)))
            let share = jog / main
            if share > 0.5 {
                let cap = max(2, Int((8 - (share - 0.5) / 0.3 * 6).rounded(.down)))
                rounds = min(rounds, cap)
            }
            var jogLeft = jog
            var walkLeft = walkTotal
            for round in 0..<rounds {
                let remaining = Double(rounds - round)
                let run = floor(jogLeft / remaining)
                let walk = floor(walkLeft / remaining)
                add("Easy jog", run, "Short steps, relaxed shoulders. Keep enough breath for a conversation.", .jog)
                add("Walk", walk, "Recover at your own pace. Walking is part of the plan.", .walk)
                jogLeft -= run
                walkLeft -= walk
            }
        }
        add("Cool down", 300, "Slow your steps gradually and let your breathing settle.", .coolDown)
        return result
    }
}

extension EleRunStore {
    var todayPlan: TrainingPlan { state.activeSession?.plan ?? trainingPlan(at: .now) }
    var workoutOptions: WorkoutOptions { preferences.workoutOptions ?? WorkoutOptions() }
    func trainingPlan(at date: Date, kind: WorkoutKind? = nil) -> TrainingPlan {
        TrainingEngine.plan(state: state, at: date, kind: kind)
    }
}
