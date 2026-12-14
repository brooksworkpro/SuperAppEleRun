import Foundation

extension EleRunStore {
    /// Schedule-only save: never resolves measurements or re-runs Health opt-outs.
    @discardableResult
    func saveFirstRunPlan(days: [Int], minutes: Int, kind: WorkoutKind, level: JogLevel) -> Bool {
        let days = Array(Set(days.filter { (1...7).contains($0) })).sorted()
        guard !days.isEmpty, [20, 30, 45, 60].contains(minutes) else { return false }
        var next = state
        next.profile.runDays = days
        next.profile.sessionMinutes = minutes
        var preferences = self.preferences
        preferences.preferredWorkout = kind
        // Walk & jog starts at this level; Easy walk keeps it for when Walk & jog is chosen.
        preferences.startingJog = StartingJog(level: level, setAt: .now)
        next.preferences = preferences
        return commit(next)
    }

    /// Starts Walk & jog again at this level. Saved workouts and Easy walk progress stay.
    func setStartingJog(_ level: JogLevel) {
        var preferences = self.preferences
        preferences.startingJog = StartingJog(level: level, setAt: .now)
        setPreferences(preferences)
    }
}
