import Foundation

extension EleRunStore {
    /// Display-only elapsed activity; unlike dayMinutes, vigorous effort is not doubled.
    func dayActiveMinutes(_ date: Date) -> Double {
        displayWorkouts(on: date).reduce(0) { total, workout in
            total + displayMinutes(workout)
        }
    }

    func dayLightMinutes(_ date: Date) -> Double {
        displayWorkouts(on: date).filter { $0.effort == .light }.reduce(0) { total, workout in
            total + displayMinutes(workout)
        }
    }

    private func displayWorkouts(on date: Date) -> [WorkoutRecord] {
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: date)
        return workouts.filter { calendar.startOfDay(for: $0.date) == day }
    }

    private func displayMinutes(_ workout: WorkoutRecord) -> Double {
        workout.seconds.isFinite ? max(0, workout.seconds) / 60 : 0
    }
}
