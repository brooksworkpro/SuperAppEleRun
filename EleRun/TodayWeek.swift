import Foundation

extension TodayReading {
    /// One local calendar week. Only saved records contribute to totals.
    struct Week {
        struct Day: Identifiable {
            enum Slot: Equatable {
                case session(String, Int), check, active(Int), rest, off, held, empty
            }
            var id: Date { date }
            let date: Date
            let isToday: Bool
            let workouts: [WorkoutRecord]
            let slot: Slot

            var minutes: Double { workouts.reduce(0) { $0 + $1.seconds } / 60 }
            var light: Double { workouts.filter { $0.effort == .light }.reduce(0) { $0 + $1.seconds } / 60 }
            var scheduled: Int? {
                switch slot {
                case .session(_, let minutes), .active(let minutes): minutes
                default: nil
                }
            }
            var status: String {
                switch slot {
                case let .session(name, minutes): "\(name) · \(minutes) min"
                case .active: "Workout in progress"
                case .check: "Fitness check due"
                case .rest: "Rest day"
                case .off: "Plan paused"
                case .held: "Workouts on hold"
                case .empty: workouts.isEmpty ? "No workout saved" : "Saved workouts"
                }
            }
        }

        let days: [Day]
        let sessions: WeekSessions?
        let active: Double
        let credit: Double
        let kilometers: Double?
        var maximum: Double { max(45, days.map { max($0.minutes, Double($0.scheduled ?? 0)) }.max() ?? 0) }

        init(state: SavedState, today: TodayCard, plan: TrainingPlan?, upcoming: [UpcomingDay],
             now: Date = .now, calendar: Calendar = .current) {
            let week = MondayWeek.containing(now, calendar: calendar)
            let base = calendar.startOfDay(for: now)
            let records = state.workouts.filter {
                $0.date >= week.start && $0.date < week.end && $0.seconds.isFinite && $0.seconds > 0
            }.sorted { $0.date > $1.date }
            let byDay = Dictionary(grouping: records) { calendar.startOfDay(for: $0.date) }
            let paused = state.preferences?.planPaused == true
            let count = TodayReading.weekSessions(state, now: now, calendar: calendar)
            sessions = paused || count.planned == 0 ? nil : count
            active = records.reduce(0) { $0 + $1.seconds } / 60
            credit = records.reduce(0) { $0 + $1.heartMinutes }
            let known = records.compactMap(\.completedDistanceKM)
            kilometers = known.isEmpty ? nil : known.reduce(0, +)

            func slot(_ date: Date) -> Day.Slot {
                if date < base { return .empty }
                if today == .safetyHold { return .held }
                if date == base {
                    switch today {
                    case .inProgress: return .active(plan?.minutes ?? 0)
                    case .checkDue: return .check
                    case .done: return .empty
                    case .planned:
                        if let plan { return .session(WorkoutKind.displayName(plan.title), plan.minutes) }
                    case .safetyHold, .rest: break
                    }
                }
                if paused { return .off }
                if let day = upcoming.first(where: { $0.date == date }) {
                    return day.checkDue ? .check : .session(day.name, day.minutes)
                }
                return state.isDemo && date > base ? .empty : .rest
            }

            days = (0..<7).compactMap { index in
                guard let date = calendar.date(byAdding: .day, value: index, to: week.start) else { return nil }
                return Day(date: date, isToday: date == base, workouts: byDay[date] ?? [], slot: slot(date))
            }
        }
    }
}

extension EleRunStore {
    var todayWeek: TodayReading.Week {
        let current = todayCard
        let plan: TrainingPlan? = switch current {
        case .planned, .inProgress: todayPlan
        default: nil
        }
        let ahead = UpcomingDays.list(state, cardio: cardioStatus, nextCheck: nextCheck,
                                      limit: runDays.count, before: weekInterval.end)
        return TodayReading.Week(state: state, today: current, plan: plan, upcoming: ahead)
    }
}
