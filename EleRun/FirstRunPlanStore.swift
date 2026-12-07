import Foundation

extension EleRunStore {
    /// Schedule-only save: never resolves measurements or re-runs Health opt-outs.
    @discardableResult
    func saveFirstRunPlan(days: [Int], minutes: Int, kind: WorkoutKind) -> Bool {
        let days = Array(Set(days.filter { (1...7).contains($0) })).sorted()
        guard !days.isEmpty, [20, 30, 45, 60].contains(minutes) else { return false }
        var next = state
        next.profile.runDays = days
        next.profile.sessionMinutes = minutes
        var preferences = self.preferences
        preferences.preferredWorkout = kind
        next.preferences = preferences
        return commit(next)
    }
}
