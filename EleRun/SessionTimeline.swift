import Foundation

/// A read-only time axis. Phase widths and hit testing use the same active seconds.
/// Recordings can stop partway through a phase, without changing the saved plan.
struct SessionTimeline: Equatable {
    struct Step: Identifiable, Equatable {
        let id: Int
        let phase: WorkoutPhase
        let start: Double
        let end: Double
        var duration: Double { end - start }

        /// Relative heights distinguish the instructions, including brisk walking.
        /// They are not measurements of speed, heart rate or altitude.
        var height: Double {
            if phase.isHard { return 1 }
            switch phase.resolvedKind {
            case .warmUp, .coolDown: return 0.29
            case .walk: return 0.52
            case .jog: return 0.82
            }
        }
    }

    let steps: [Step]
    let duration: Double

    init(_ phases: [WorkoutPhase], through limit: Double? = nil) {
        var result: [Step] = []
        var cursor = 0.0
        let stop = limit ?? .infinity
        for phase in phases {
            guard cursor < stop else { break }
            guard phase.seconds.isFinite, phase.seconds > 0 else { continue }
            let end = min(stop, cursor + phase.seconds)
            guard end.isFinite, end > cursor, end < Double(Int.max) else { break }
            result.append(Step(id: result.count, phase: phase, start: cursor, end: end))
            cursor = end
        }
        steps = result
        duration = cursor
    }

    func step(at elapsed: Double) -> Step? {
        steps.first { elapsed < $0.end } ?? steps.last
    }

    func time(at fraction: Double) -> Double {
        duration * min(1, max(0, fraction.isFinite ? fraction : 0))
    }

    func position(of step: Step) -> String {
        let like = steps.filter {
            $0.phase.resolvedKind == step.phase.resolvedKind && $0.phase.isHard == step.phase.isHard
        }
        guard like.count > 1, let index = like.firstIndex(of: step) else { return step.phase.title }
        return "\(step.phase.title) \(index + 1) of \(like.count)"
    }
}

extension ActiveSession {
    /// Sparse IDs in older plans do not identify a position in the workout.
    func wristPlan(for phase: WorkoutPhase) -> WatchLink.PlanProgress? {
        let steps = phases
        guard let index = steps.firstIndex(where: { $0.id == phase.id }) else { return nil }
        return WatchLink.PlanProgress(index: index + 1, count: steps.count, total: totalSeconds,
                                      next: index + 1 < steps.count ? steps[index + 1].title : nil)
    }
}

/// Only the original active clock can complete a repeat.
struct TrainingRecap {
    let plan: TrainingPlan
    let timeline: SessionTimeline
    let completed: Int
    let total: Int
    let workSeconds: Double
    let focus: String
    var fraction: Double { min(1, timeline.duration / plan.totalSeconds) }

    init?(_ workout: WorkoutRecord) {
        guard let plan = workout.repeatPlan, plan.totalSeconds <= 86_400,
              let seconds = workout.capture?.recordedSeconds,
              seconds.isFinite, seconds > 0, seconds <= 86_400 else { return nil }
        self.plan = plan
        let recorded = SessionTimeline(plan.phases, through: seconds)
        timeline = recorded
        let intervals = plan.isInterval, jogs = plan.jogSeconds > 0
        func selected(_ phase: WorkoutPhase) -> Bool {
            intervals ? phase.isHard : phase.resolvedKind == (jogs ? .jog : .walk)
        }
        let efforts = recorded.steps.filter { selected($0.phase) }
        completed = efforts.filter { $0.duration + 0.0001 >= $0.phase.seconds }.count
        total = plan.phases.filter(selected).count
        workSeconds = efforts.reduce(0) { $0 + $1.duration }
        focus = intervals ? "hard efforts" : jogs ? "jogs" : "walks"
    }

    var summary: String {
        if workSeconds == 0 {
            return timeline.steps.allSatisfy { $0.phase.resolvedKind == .warmUp }
                ? "Warm-up recorded" : "Session recorded"
        }
        let clock = WorkoutRecord.clock(workSeconds)
        if total == 1 {
            return focus == "walks" ? "\(clock) in the main walk" : focus == "jogs" ? "\(clock) jogging" : "\(clock) of hard effort"
        }
        return "\(completed) of \(total) \(focus) finished · \(clock) in those phases"
    }
}
