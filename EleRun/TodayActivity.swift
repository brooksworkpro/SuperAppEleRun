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

/// The twelve calendar weeks shown in Progress, including genuinely empty
/// weeks. Use the saved summaries only, and keep active and weighted time apart.
struct ActivityWeek: Identifiable {
    let id: Date
    let workouts: [WorkoutRecord]
    let minutes: Double
    let activeSeconds: Double

    static func history(_ workouts: [WorkoutRecord], now: Date, calendar: Calendar = .current) -> [Self] {
        let current = MondayWeek.containing(now, calendar: calendar)
        guard let first = calendar.date(byAdding: .day, value: -77, to: current.start) else { return [] }
        let within = workouts.filter { $0.date >= first && $0.date < current.end }
        let grouped = Dictionary(grouping: within) { MondayWeek.containing($0.date, calendar: calendar).start }
        return (0..<12).compactMap { index in
            guard let start = calendar.date(byAdding: .day, value: (index - 11) * 7, to: current.start) else { return nil }
            let records = (grouped[start] ?? []).sorted { $0.date > $1.date }
            return Self(id: start, workouts: records, minutes: records.reduce(0) { $0 + $1.heartMinutes },
                        activeSeconds: records.reduce(0) { $0 + $1.seconds })
        }
    }
}
