import Foundation

/// One specific, verifiable observation at a time. Optional studio recordings
/// can be delivered coach by coach without altering the existing voice library.
enum CoachMoment: String, CaseIterable {
    case firstJog, mile, fiveK, record, consistency, unlock, summit, completion, ghost, fitness, returning

    var message: String {
        switch self {
        case .firstJog: "You finished your first full jog interval. Remember how that pace felt."
        case .mile: "Your first recorded mile is in the books. The whole distance counts, walks included."
        case .fiveK: "Five kilometres in one outing. That’s a first for your saved GPS workouts."
        case .record: "You held a longer jog interval than before. Compare today’s effort with your last one."
        case .consistency: "Three active days this week. Take a look at how they fit together in Progress."
        case .unlock: "You earned a new reward. You can see it in Awards."
        case .summit: "You reached a virtual summit. Open the flag to see the climb that got you there."
        case .ghost: "Your previous outing is your reference. Follow your own rhythm."
        case .fitness: "Your latest cardio age estimate is lower. Open your trend to see the change."
        case .returning: "Welcome back. Start with an easy walk and find your rhythm."
        case .completion: "Before you move on, record how this session felt."
        }
    }

    static func finish(_ workout: WorkoutRecord, highlight: ClimbHighlight?, summit: Bool,
                       reward: Bool, history: [WorkoutRecord], calendar: Calendar = .current) -> Self {
        if summit { return .summit }
        if let moment = highlight?.moment { return moment }
        if reward { return .unlock }
        let start = MondayWeek.containing(workout.date, calendar: calendar).start
        let days = Set(history.filter { $0.date >= start && $0.date <= workout.date && $0.seconds >= 600 && $0.seconds <= 86_400 }
            .map { calendar.startOfDay(for: $0.date) })
        if days.count == 3, workout.seconds >= 600, days.contains(calendar.startOfDay(for: workout.date)) {
            return .consistency
        }
        return .completion
    }
}
