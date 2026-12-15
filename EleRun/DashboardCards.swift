import SwiftUI

/// Under Today's panel: the goals, where the number comes from and what moves it.
struct CardioAgeCard: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize

    /// An estimate or a milestone takes the comparison's place over the number. At accessibility
    /// text sizes it's here too, because the lines over the number only grow so far.
    private var showsComparison: Bool {
        typeSize.isAccessibilitySize || store.isProfileEstimate || (!store.state.isDemo && store.state.fitnessJourney?.pending != nil)
    }

    var body: some View {
        if store.cardioAge != nil {
            VStack(alignment: .leading, spacing: Space.x12) {
                VStack(alignment: .leading, spacing: Space.x4) {
                    Text("Cardio age").font(RunType.headline)
                    if showsComparison, let comparison = store.cardioComparison {
                        Text(comparison.text).font(RunType.subheadline).foregroundStyle(RunStyle.climbText)
                    }
                }
                CardioGoalRow().dynamicTypeSize(...DynamicTypeSize.accessibility1)
                VStack(alignment: .leading, spacing: Space.x4) {
                    if let source { Text(source).foregroundStyle(RunStyle.primaryText) }
                    if let moves = store.movesCardioAge {
                        Text(moves).foregroundStyle(RunStyle.climbText).accessibilityIdentifier("today.movesCardioAge")
                    }
                }.font(RunType.footnote).fixedSize(horizontal: false, vertical: true)
            }.climbPanel().accessibilityElement(children: .contain)
        }
    }

    private var source: String? {
        store.isProfileEstimate ? "Profile estimate" : store.fitnessResults.last.map { TodayReading.source($0) }
    }
}

struct WeekActivityCard: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    var plannedMinutes: Double? = nil
    private var days: [Date] { store.weekActivityDays }
    private var activeMinutes: Double { days.reduce(0) { $0 + store.dayActiveMinutes($1) } }
    private var maximum: Double { max(45, days.map { store.dayActiveMinutes($0) }.max() ?? 0) }
    private var summary: String {
        let distances = store.weekWorkouts.compactMap(\.completedDistanceKM)
        let distance = TodayWorkoutReading.distance(distances.isEmpty ? nil : distances.reduce(0, +),
                                                    units: store.preferences.units, precision: 1)
        return "\(Int(activeMinutes)) min · \(distance)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.x16) {
            header
            HStack(alignment: .bottom, spacing: Space.x12) {
                ForEach(days, id: \.self) { day in
                    WeekActivityDay(date: day, active: store.dayActiveMinutes(day), light: store.dayLightMinutes(day),
                                    maximum: maximum, planned: Calendar.current.isDateInToday(day) ? plannedMinutes : nil)
                }
            }.dynamicTypeSize(...DynamicTypeSize.accessibility1) // seven columns
            Text("\(Int(store.weekMinutes)) of 150 guideline minutes. Light minutes (faded) don't count.")
                .font(RunType.footnote).foregroundStyle(RunStyle.climbText)
                .fixedSize(horizontal: false, vertical: true)
        }.climbPanel().accessibilityElement(children: .contain).accessibilityIdentifier("today.weekActivity")
    }

    private var header: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.x4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Space.x8))
        let sessions = store.weekSessions
        return layout {
            VStack(alignment: .leading, spacing: Space.x4) {
                Text("This week").font(RunType.headline)
                if !store.preferences.planPaused, sessions.planned > 0 {
                    Text(sessions.text).font(RunType.subheadline).foregroundStyle(RunStyle.climbText)
                }
            }.frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
            Text(summary).font(RunType.subheadline).foregroundStyle(RunStyle.climbText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct WeekActivityDay: View {
    let date: Date
    let active: Double
    let light: Double
    let maximum: Double
    let planned: Double?
    private var today: Bool { Calendar.current.isDateInToday(date) }
    private var height: CGFloat { 72 * min(1, active / maximum) }
    private var lightFraction: Double { active > 0 ? min(1, light / active) : 0 }
    private var weekday: String { date.formatted(.dateTime.weekday(.narrow)) }
    private var topLabel: String { planned != nil ? "Plan" : active > 0 ? "\(Int(active))" : "" }

    var body: some View {
        VStack(spacing: Space.x8) {
            Text(topLabel).font(RunType.caption).foregroundStyle(RunStyle.climbText)
                .lineLimit(1).minimumScaleFactor(0.7).frame(minHeight: 18)
            track
            Text(weekday).font(.caption.weight(today ? .semibold : .medium))
                .foregroundStyle(today ? RunStyle.primaryText : RunStyle.climbText)
        }.frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(date.formatted(.dateTime.weekday(.wide)))\(today ? ", today" : ""), \(Int(active)) active minutes, \(Int(light)) light minutes\(planned.map { ", \(Int($0)) minutes planned" } ?? "")")
    }

    private var track: some View {
        ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.white.opacity(0.1))
            if active > 0 {
                VStack(spacing: 0) {
                    Rectangle().fill(RunStyle.orange).frame(height: height * (1 - lightFraction))
                    Rectangle().fill(RunStyle.orange.opacity(0.38)).frame(height: height * lightFraction)
                }.frame(height: height).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            if let planned {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(RunStyle.climbText, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    .frame(height: max(3, 72 * min(1, planned / maximum)))
            }
        }.frame(height: 72)
    }
}
