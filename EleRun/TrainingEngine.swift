import Foundation
import SwiftUI

/// WHO/AHA: start small, increase gradually, and return gradually after a break.
/// ACSM (Garber 2011): individualize frequency, duration and intensity to responses.
/// NHS C25K supplies the beginner 60-second jog / 90-second walk example.
/// 1.10 is the owner's requested planning ceiling, NOT a validated safety formula.
/// See ResearchSources and the in-app evidence notes; no HR/VO2/fitness score is computed.
enum TrainingEngine {
    static let weeklyCeiling = 1.10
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
        let chosenKind = kind ?? preferences.preferredWorkout ?? (preferences.startingStage == 0 ? .walk : .walkRun)
        let minutes = min(60, max(20, state.profile.sessionMinutes ?? 20))
        let days = Array(Set((state.profile.runDays ?? [2, 4, 6]).filter { (1...7).contains($0) })).sorted()
        let config = TrainingConfiguration(kind: chosenKind, minutes: minutes, days: days)
        let history = TrainingHistory(state: state, at: date, configuration: config, calendar: calendar)
        let targetMain = Double(minutes * 60) - bookends
        // Leave five minutes of room below the chosen upper limit before building duration.
        let startingMain = max(300, targetMain - 300)
        let rounds = min(8, Int(startingMain / 150))
        let starter = Dose(main: startingMain, jog: chosenKind == .walk ? 0 : Double(rounds * 60))
        let last = history.lastPlan
        let base = Dose(main: min(targetMain, last?.mainSeconds ?? starter.main),
                        jog: chosenKind == .walk ? 0 : min(targetMain, last?.jogSeconds ?? starter.jog))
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
            return (Dose(main: starter.main, jog: 0), .symptoms,
                    "Your check-in includes warning symptoms. Hold off on exercise and seek medical advice.")
        }
        if history.poorRecovery || history.difficultRecently || history.incompleteRecently {
            // Use what the person actually managed, never a fixed percentage reduction or stage penalty.
            let lastTime = history.workouts.first?.seconds ?? (base.main + bookends)
            let main = min(base.main, max(60, lastTime - bookends))
            return (Dose(main: main, jog: 0), .easier,
                    "An easier walk based on your recent effort or recovery. Rest is always an option.")
        }
        if history.returning {
            return (Dose(main: min(base.main, starter.main), jog: min(base.jog, starter.jog)), .returning,
                    "An easier session to rebuild after your break. There is nothing to make up.")
        }
        if history.configuration.kind == .walkRun && history.joggedYesterday {
            return (Dose(main: base.main, jog: 0), .recoveryWalk,
                    "A walking day to leave recovery time between jogs.")
        }
        if history.introducing {
            return (base, .starting,
                    "A gentle start for your chosen days and time. Keep the first two weeks comfortable.")
        }
        if !history.recoveryReported {
            return (base, .hold, "Keeping this session steady until a recent check-in confirms how you are recovering.")
        }
        if history.vigorousRecently {
            return (base, .hold, "Keeping it steady because recent activity felt vigorous. Comfortable movement comes first.")
        }
        if history.missedRecently || !history.consistentPriorWeek {
            return (base, .hold, "Repeating a manageable session while you rebuild a regular routine.")
        }
        if history.distanceAlreadyIncreased {
            return (base, .hold, "You have already covered more ground recently. Keeping today's time and jogs steady.")
        }
        if history.increasedThisWeek {
            return (base, .hold, "Keeping this week's small increase steady so you have time to settle into it.")
        }
        let days = Double(max(1, history.configuration.days.count))
        let weeklyTime = history.priorWeek.reduce(0) { $0 + $1.seconds }
        let mainCeiling = max(0, floor(weeklyTime * weeklyCeiling / days) - bookends)
        if base.main < targetMain {
            // Change duration alone, at most once per completed training week.
            let main = min(targetMain, mainCeiling, floor((base.main + bookends) * weeklyCeiling) - bookends)
            if main > base.main {
                return (Dose(main: main, jog: min(base.jog, main)), .increase,
                        "A little more time based on your recent consistency and recovery.")
            }
        } else if history.configuration.kind == .walkRun {
            if base.jog == 0 {
                // Reintroducing jogging after walking-only recovery uses the beginner example,
                // not percentage growth from zero or an assumed historical running level.
                return (Dose(main: min(base.main, starter.main), jog: starter.jog), .starting,
                        "Short beginner jogs again after a comfortable period of walking.")
            }
            let weeklyJog = history.priorWeek.reduce(0) { $0 + history.jogSeconds($1) }
            let jog = min(base.main, floor(base.jog * weeklyCeiling), floor(weeklyJog * weeklyCeiling / days))
            if jog > base.jog && mainCeiling >= base.main {
                return (Dose(main: base.main, jog: jog), .increase,
                        "Slightly more jogging based on your recent consistency and recovery.")
            }
        }
        return (base, .hold, "A comfortable repeat within your chosen session time. Consistency is progress too.")
    }

    private static func phases(main: Double, jog: Double) -> [WorkoutPhase] {
        let main = max(60, floor(main))
        let jog = max(0, min(main, floor(jog)))
        var result = [WorkoutPhase(id: 0, title: "Warm up", seconds: 300,
                                  cue: "Walk gently. Let your breathing find its rhythm.")]
        func add(_ title: String, _ seconds: Double, _ cue: String) {
            if seconds > 0 { result.append(WorkoutPhase(id: result.count, title: title, seconds: seconds, cue: cue)) }
        }
        if jog == 0 {
            add("Easy walk", main, "Choose a comfortable pace. You should still be able to talk.")
        } else if jog == main {
            add("Easy jog", main, "Keep enough breath for a conversation. You can walk whenever you need to.")
        } else {
            // Partition a time budget only. No pace, intensity or fitness is inferred.
            let rounds = min(8, max(1, Int(jog / 60)))
            var jogLeft = jog
            var walkLeft = main - jog
            for round in 0..<rounds {
                let remaining = Double(rounds - round)
                let run = floor(jogLeft / remaining)
                let walk = floor(walkLeft / remaining)
                add("Easy jog", run, "Short steps, relaxed shoulders. Keep enough breath for a conversation.")
                add("Walk", walk, "Recover at your own pace. Walking is part of the plan.")
                jogLeft -= run
                walkLeft -= walk
            }
        }
        add("Cool down", 300, "Slow your steps gradually and let your breathing settle.")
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

struct PlanTimeline: View {
    let phases: [WorkoutPhase]
    var body: some View {
        GeometryReader { geometry in
            let total = max(1, phases.reduce(0) { $0 + $1.seconds })
            let width = max(1, geometry.size.width - CGFloat(max(0, phases.count - 1)) * 2)
            HStack(spacing: 2) {
                ForEach(phases) { phase in
                    Capsule().fill(phase.title == "Easy jog" ? RunStyle.orange : RunStyle.blue.opacity(0.5))
                        .frame(width: max(1, width * phase.seconds / total))
                }
            }
        }.frame(height: 10).accessibilityLabel("Workout phases, with jogs in orange and walks in blue")
    }
}
