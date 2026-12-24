import SwiftUI

/// Each value is an observation or one of the runner's chosen goals. No inferred
/// progress from time spent exercising, and no percentage based on an estimate.
struct CardioAgeCard: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    let open: (TodayDestination) -> Void

    var body: some View {
        if let goals = store.cardioGoals, let age = store.cardioAge {
            VStack(alignment: .leading, spacing: Space.x12) {
                HStack {
                    Text("Cardio age").font(RunType.headline).accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button { open(.goal) } label: { Text("Change goal").minimumTapTarget() }
                        .font(RunType.footnote).foregroundStyle(RunStyle.onGlass(RunStyle.accentText))
                        .frame(minHeight: 44).accessibilityIdentifier("cardio.changeGoal")
                }
                TodayGoalSteps(goals: goals, age: age, isEstimate: store.isProfileEstimate)
                    .accessibilityIdentifier("cardio.goal")
                if typeSize.isAccessibilitySize || store.isProfileEstimate || store.state.fitnessJourney?.pending != nil,
                   let comparison = store.cardioComparison {
                    Text(comparison.text).font(RunType.subheadline)
                }
                Divider()
                Button { open(.fitness) } label: {
                    HStack(spacing: Space.x12) {
                        VStack(alignment: .leading, spacing: Space.x4) {
                            if let source { Text(source).font(RunType.subheadline).foregroundStyle(RunStyle.primaryText) }
                            if let moves = store.movesCardioAge {
                                Text(moves).font(RunType.footnote).foregroundStyle(RunStyle.climbText)
                                    .accessibilityIdentifier("today.movesCardioAge")
                            }
                        }.frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: "chevron.forward").font(.footnote.bold()).accessibilityHidden(true)
                    }.frame(minHeight: 44).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityHint("View fitness details")
            }.fixedSize(horizontal: false, vertical: true).climbPanel().accessibilityElement(children: .contain)
        }
    }

    private var source: String? {
        store.isProfileEstimate ? "Profile estimate" : store.fitnessResults.last.map { TodayReading.source($0) }
    }
}

struct TodayGoalSteps: View {
    let goals: CardioGoals
    let age: Double
    let isEstimate: Bool
    @Environment(\.dynamicTypeSize) private var typeSize
    var body: some View {
        let vertical = typeSize.isAccessibilitySize
        let layout = vertical ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.x12))
            : AnyLayout(HStackLayout(alignment: .top, spacing: Space.x8))
        layout {
            point(isEstimate ? "Estimate" : "Current", age, color: RunStyle.primaryText)
            if let next = goals.next, !goals.allReached {
                point("Next step", Double(next), color: RunStyle.onGlass(RunStyle.accentText))
            }
            point(goals.allReached ? "Goal reached" : "Main goal", Double(goals.main),
                  color: RunStyle.onGlass(RunStyle.positiveText))
        }
    }

    private func point(_ title: String, _ value: Double, color: Color) -> some View {
        let label = FitnessScience.ageLabel(value)
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Space.x12))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: Space.x4))
        return layout {
            Text(title).font(RunType.footnote).foregroundStyle(RunStyle.climbText)
            Text(label).font(RunType.stat).foregroundStyle(color).monospacedDigit()
        }.frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .ignore).accessibilityLabel(title).accessibilityValue("\(label) years")
    }
}

struct WeekActivityCard: View {
    let week: TodayReading.Week
    let units: RunUnits
    let open: (TodayDestination) -> Void
    @State private var selected: Date?
    @Environment(\.dynamicTypeSize) private var typeSize

    private var focused: TodayReading.Week.Day? {
        week.days.first { $0.date == selected } ?? week.days.first(where: \.isToday)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.x16) {
            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.x4))
                : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Space.x8))
            layout {
                Text("This week").font(.title3.bold()).accessibilityAddTraits(.isHeader)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let sessions = week.sessions {
                    Text(sessions.text).font(RunType.subheadline).foregroundStyle(RunStyle.climbText)
                }
            }
            let focus = focused
            let maximum = week.maximum
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(week.days) { day in
                    let chosen = focus?.id == day.id
                    Button { selected = day.date } label: {
                        WeekColumn(day: day, maximum: maximum, selected: chosen)
                    }.buttonStyle(.plain).accessibilityAddTraits(chosen ? .isSelected : [])
                        .accessibilityHint("Show day details")
                        .accessibilityIdentifier("today.week.day.\(Calendar.current.component(.weekday, from: day.date))")
                }
            }.dynamicTypeSize(...DynamicTypeSize.xxLarge)
            if week.days.contains(where: { $0.scheduled != nil }) {
                HStack(spacing: Space.x8) {
                    Capsule().strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                        .frame(width: 20, height: 10).accessibilityHidden(true)
                    Text("Planned time")
                }.font(RunType.footnote).foregroundStyle(RunStyle.climbText)
            }
            if let focus {
                detail(focus)
            }
            Divider()
            let distance = TodayWorkoutReading.distance(week.kilometers, units: units, precision: 1)
            Text("\(Int(week.active)) active min · \(distance)").font(RunType.headline)
            VStack(alignment: .leading, spacing: Space.x8) {
                GeometryReader { bounds in
                    let progress = min(1, max(0, week.credit / 150))
                    Capsule().fill(.white.opacity(0.12))
                        .overlay(alignment: .leading) {
                            Capsule().fill(RunStyle.goal).frame(width: bounds.size.width * progress)
                        }
                }.frame(height: 6).accessibilityHidden(true)
                Text("\(Int(week.credit)) of 150 guideline minutes. Light activity doesn’t count. Vigorous minutes count twice.")
                    .font(RunType.footnote).foregroundStyle(RunStyle.climbText)
            }
        }.fixedSize(horizontal: false, vertical: true)
            .climbPanel().accessibilityElement(children: .contain).accessibilityIdentifier("today.weekActivity")
            .onChange(of: week.days.first(where: \.isToday)?.id) { _, _ in selected = nil }
    }

    private func detail(_ day: TodayReading.Week.Day) -> some View {
        VStack(alignment: .leading, spacing: Space.x4) {
            Text(day.date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
                .font(RunType.footnote).foregroundStyle(RunStyle.climbText)
            switch day.slot {
            case .session:
                row(day.status, icon: "calendar") { open(.day(day.date)) }
            case .active:
                row("Return to workout", icon: "timer") { open(.workout) }
            case .check:
                row(day.status, icon: "heart.text.square") { open(.fitness) }
            default:
                if day.workouts.isEmpty {
                    Text(day.status).font(RunType.headline).frame(minHeight: 44)
                }
            }
            ForEach(day.workouts) { workout in
                let time = WorkoutRecord.clock(workout.seconds)
                row("\(WorkoutKind.displayName(workout.title)) · \(time)", icon: "checkmark.circle.fill") {
                    open(.summary(workout))
                }
            }
        }
        .padding(.horizontal, Space.x12).padding(.vertical, Space.x8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: Radius.control))
    }

    private func row(_ label: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: Space.x8) {
                Image(systemName: icon).foregroundStyle(RunStyle.onGlass(RunStyle.accentText))
                Text(label).font(RunType.headline)
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward").font(.footnote.bold())
            }.frame(minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(label)
    }
}

private struct WeekColumn: View {
    let day: TodayReading.Week.Day
    let maximum: Double
    let selected: Bool
    private var highlight: Color { RunStyle.onGlass(RunStyle.accentText) }

    var body: some View {
        let name = day.date.formatted(.dateTime.weekday(.narrow))
        let date = day.date.formatted(.dateTime.day())
        VStack(spacing: Space.x8) {
            Text(name).font(RunType.caption).foregroundStyle(day.isToday ? highlight : RunStyle.climbText)
            Text(date).font(.subheadline.bold()).lineLimit(1).minimumScaleFactor(0.7)
                .frame(width: 32, height: 32)
                .foregroundStyle(selected ? RunStyle.actionLabel : RunStyle.primaryText)
                .background(Circle().fill(selected ? RunStyle.orange : .clear))
                .overlay { if day.isToday && !selected { Circle().strokeBorder(highlight) } }
            track
        }
        .frame(maxWidth: .infinity).contentShape(Rectangle()).accessibilityElement(children: .ignore)
        .accessibilityLabel("\(day.date.formatted(.dateTime.weekday(.wide).month().day()))\(day.isToday ? ", today" : "")")
        .accessibilityValue("\(day.status), \(Int(day.minutes)) active minutes, \(Int(day.light)) light minutes")
    }

    private var track: some View {
        let height = 72 * day.minutes / maximum
        let light = 72 * day.light / maximum
        return ZStack(alignment: .bottom) {
            Capsule().fill(.white.opacity(0.09))
            if day.minutes > 0 {
                VStack(spacing: 0) {
                    Rectangle().fill(RunStyle.orange).frame(height: max(0, height - light))
                    Rectangle().fill(RunStyle.orange.opacity(0.38)).frame(height: light)
                }.clipShape(Capsule())
            }
            if let planned = day.scheduled {
                Capsule().strokeBorder(RunStyle.climbText, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    .frame(height: max(3, 72 * Double(planned) / maximum))
            } else if day.slot == .check {
                Image(systemName: "heart.fill").font(.caption).foregroundStyle(highlight).padding(.bottom, 6)
            }
        }.frame(width: 19, height: 72)
    }
}
