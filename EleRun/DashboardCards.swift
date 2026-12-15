import SwiftUI

/// The cardio age dial straight on the background, its goals, its source and what moves it.
struct CardioAgeDial: View {
    @Environment(EleRunStore.self) private var store
    var width: CGFloat = .infinity
    /// Off while the header already offers profile setup.
    var offersSetup = true
    let action: () -> Void
    let profileAction: () -> Void
    let milestoneAction: (FitnessMilestone) -> Void

    var body: some View {
        VStack(spacing: Space.x12) {
            Button(action: action) {
                CardioAgeGauge(cardioAge: store.cardioAge, realAge: store.profile.age,
                               restingHeartRate: Double(store.profile.restingHR))
                    .frame(maxWidth: width)
                    .frame(maxWidth: .infinity)
                    // Larger text would overlap inside the dial; VoiceOver reads it in full.
                    .dynamicTypeSize(...DynamicTypeSize.xLarge)
            }.buttonStyle(.plain).accessibilityHint("View fitness details")
            CardioGoalRow().dynamicTypeSize(...DynamicTypeSize.accessibility1)
            VStack(spacing: Space.x4) {
                source
                if let moves = store.movesCardioAge {
                    Text(moves).font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
                        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity).accessibilityIdentifier("today.movesCardioAge")
                }
            }
            if !store.state.isDemo, let milestone = store.state.fitnessJourney?.pending {
                Button { milestoneAction(milestone) } label: {
                    Chip(title: "A milestone to celebrate", symbol: "party.popper").minimumTapTarget()
                }.buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder private var source: some View {
        if store.isProfileEstimate {
            Button(action: action) {
                HStack(spacing: Space.x12) {
                    Image(systemName: "stopwatch").font(RunType.body)
                        .foregroundStyle(RunStyle.measuredNumber)
                        .frame(width: 30, height: 30)
                        .background(RunStyle.measuredNumber.opacity(0.12), in: RoundedRectangle(cornerRadius: Radius.icon))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: Space.x4) {
                        Text("Get your measured number").font(RunType.headline).foregroundStyle(RunStyle.primaryText)
                        Text("\(store.cardioAge.map(FitnessScience.ageLabel) ?? "—") is a profile estimate · 1-mile walk test")
                            .font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.right").font(RunType.caption).foregroundStyle(RunStyle.tertiaryText)
                        .accessibilityHidden(true)
                }.frame(minHeight: 44).contentShape(Rectangle())
            }.buttonStyle(.plain).padding(.bottom, Space.x4).accessibilityIdentifier("today.measuredNumber")
        } else if let result = store.fitnessResults.last {
            Text(TodayReading.source(result))
                .font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
                .multilineTextAlignment(.center)
        } else if offersSetup {
            Button("Set up profile", action: profileAction).buttonStyle(SecondaryButtonStyle())
        }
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
                .font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }.emberCard().accessibilityElement(children: .contain).accessibilityIdentifier("today.weekActivity")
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
                    Text(sessions.text).font(RunType.subheadline).foregroundStyle(RunStyle.secondaryText)
                }
            }.frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
            Text(summary).font(RunType.subheadline).foregroundStyle(RunStyle.secondaryText)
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
            Text(topLabel).font(RunType.caption).foregroundStyle(RunStyle.secondaryText)
                .lineLimit(1).minimumScaleFactor(0.7).frame(minHeight: 18)
            track
            Text(weekday).font(.caption.weight(today ? .semibold : .medium))
                .foregroundStyle(today ? RunStyle.primaryText : RunStyle.secondaryText)
        }.frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(date.formatted(.dateTime.weekday(.wide)))\(today ? ", today" : ""), \(Int(active)) active minutes, \(Int(light)) light minutes\(planned.map { ", \(Int($0)) minutes planned" } ?? "")")
    }

    private var track: some View {
        ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: 10, style: .continuous).fill(RunStyle.elevated)
            if active > 0 {
                VStack(spacing: 0) {
                    Rectangle().fill(RunStyle.orange).frame(height: height * (1 - lightFraction))
                    Rectangle().fill(RunStyle.orange.opacity(0.38)).frame(height: height * lightFraction)
                }.frame(height: height).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            if let planned {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(RunStyle.secondaryText, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    .frame(height: max(3, 72 * min(1, planned / maximum)))
            }
        }.frame(height: 72)
    }
}
