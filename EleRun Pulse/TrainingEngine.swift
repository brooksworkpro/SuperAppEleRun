import Foundation
import SwiftUI

/// Original Rork walk/run ladder, with conservative progression and no inferred clinical gains.
enum TrainingEngine {
    struct Step {
        let jog: Double
        let walk: Double
        let repetitions: Int
        var continuous: Double = 0
        var title: String {
            if continuous > 0 { return "Continuous easy jog" }
            if jog == 0 { return "Easy walk" }
            return "\(WorkoutRecord.clock(jog)) jog / \(WorkoutRecord.clock(walk)) walk"
        }
    }
    static let ladder: [Step] = [
        Step(jog: 0, walk: 0, repetitions: 1),
        Step(jog: 30, walk: 90, repetitions: 8),
        Step(jog: 60, walk: 120, repetitions: 6),
        Step(jog: 90, walk: 120, repetitions: 6),
        Step(jog: 120, walk: 120, repetitions: 6),
        Step(jog: 180, walk: 120, repetitions: 5),
        Step(jog: 180, walk: 90, repetitions: 6),
        Step(jog: 240, walk: 60, repetitions: 5),
        Step(jog: 300, walk: 60, repetitions: 5),
        Step(jog: 480, walk: 60, repetitions: 3),
        Step(jog: 600, walk: 60, repetitions: 3)
    ] + stride(from: 20, through: 60, by: 5).map {
        Step(jog: 0, walk: 0, repetitions: 1, continuous: Double($0 * 60))
    }

    static func stage(state: SavedState, at date: Date) -> Int {
        var stage = min(19, max(0, state.preferences?.startingStage ?? 1))
        var readyDays: Set<Date> = []
        var lastAdvance = Date.distantPast
        let calendar = Calendar.current
        for workout in state.workouts.sorted(by: { $0.date < $1.date }) where workout.date <= date {
            guard let feedback = workout.training, let feeling = feedback.feeling else { continue }
            if feeling == .tooMuch || feeling == .hard {
                stage = max(0, stage - (feeling == .tooMuch ? 2 : 1))
                readyDays.removeAll()
            } else if workout.seconds >= feedback.plannedSeconds * 0.7 {
                if feeling == .easy || feeling == .comfortable {
                    readyDays.insert(calendar.startOfDay(for: workout.date))
                } else { readyDays.removeAll() }
                if readyDays.count >= 2 && workout.date.timeIntervalSince(lastAdvance) >= 7 * 86_400 {
                    stage = min(19, stage + 1)
                    readyDays.removeAll()
                    lastAdvance = workout.date
                }
            }
        }
        return stage
    }

    static func plan(state: SavedState, at date: Date, walkOnly: Bool = false) -> TrainingPlan {
        let calendar = Calendar.current
        let recent = state.workouts.filter { $0.date <= date && $0.training != nil }
        let last = recent.max { $0.date < $1.date }
        var stage = stage(state: state, at: date)
        var reason = "Your saved ratings set this rung of the original EleRun ladder. Repeat it until it feels comfortable."
        let daysOff = last.map { calendar.dateComponents([.day], from: $0.date, to: date).day ?? 0 } ?? 0
        if daysOff > 10 {
            stage = max(0, stage - min(5, 1 + (daysOff - 10) / 5))
            reason = "A gentler return after \(daysOff) days away. There is nothing to make up."
        }
        let check = state.checkIns.filter { $0.date <= date && date.timeIntervalSince($0.date) <= 7 * 86_400 }
            .max { $0.date < $1.date }
        let tired = check.map { $0.energy <= 2 || ($0.overall ?? 3) <= 2 || $0.recovery == "Tired" || $0.restingHR >= state.profile.restingHR + 7 } ?? false
        let hardRecently = last.map { date.timeIntervalSince($0.date) < 86_400 && ($0.training?.feeling?.rawValue ?? 0) >= 4 } ?? false
        if tired || hardRecently {
            stage = max(0, stage - 2)
            reason = "Your recent recovery or workout rating suggests easing off. Rest is always an option."
        }
        var minutes = state.profile.sessionMinutes ?? 20
        if let first = recent.min(by: { $0.date < $1.date }) {
            let week = max(0, (calendar.dateComponents([.day], from: first.date, to: date).day ?? 0) / 7)
            if week % 4 == 3 {
                minutes = max(15, Int(Double(minutes) * 0.8))
                stage = max(0, stage - 1)
                reason = "A lighter fourth week: less time and a gentler rung, with room to recover."
            }
        }
        if walkOnly { stage = 0; reason = "An easy walking option. Choose a pace that feels comfortable today." }
        let step = ladder[stage]
        let budget = Double(max(5, minutes - 10) * 60)
        var phases = [WorkoutPhase(id: 0, title: "Warm up", seconds: 300, cue: "Walk gently. Let your breathing find its rhythm.")]
        func add(_ title: String, _ duration: Double, _ cue: String) {
            phases.append(.init(id: phases.count, title: title, seconds: duration, cue: cue))
        }
        if step.jog == 0 {
            add(step.continuous > 0 ? "Easy jog" : "Easy walk", min(budget, step.continuous > 0 ? step.continuous : budget),
                "Keep it conversational. You can walk or stop whenever you need to.")
        } else {
            var left = budget
            for _ in 0..<step.repetitions where left > 0 {
                let jog = min(step.jog, left)
                add("Easy jog", jog, "Short steps, relaxed shoulders. Keep enough breath for a conversation.")
                left -= jog
                if left > 0 {
                    let walk = min(step.walk, left)
                    add("Walk", walk, "Recover at your own pace. Walking is part of the plan.")
                    left -= walk
                }
            }
        }
        add("Cool down", 300, "Slow your steps gradually and let your breathing settle.")
        return TrainingPlan(stage: stage, title: step.title, reason: reason, phases: phases)
    }
}

extension EleRunStore {
    var todayPlan: TrainingPlan { trainingPlan(at: .now) }
    var workoutOptions: WorkoutOptions { preferences.workoutOptions ?? WorkoutOptions() }
    func trainingPlan(at date: Date, walkOnly: Bool = false) -> TrainingPlan {
        TrainingEngine.plan(state: state, at: date, walkOnly: walkOnly)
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
