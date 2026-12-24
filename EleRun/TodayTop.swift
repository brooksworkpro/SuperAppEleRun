import SwiftUI

/// The part of Today over the scene: the date or what needs attention, the week's count, and the
/// lines over the cardio age. The number and the goal label themselves belong to the scene.
struct TodayTop: View {
    struct Header {
        let age: Double?
        let isProfileEstimate: Bool
        let comparison: CardioComparison?
        let goalText: String?
        let milestone: FitnessMilestone?
        let sessions: TodayReading.WeekSessions?
        let date: Date
    }
    let header: Header
    let layout: ClimbLayout
    let corner: TodayReading.Corner
    let scroll: ClimbScroll
    let showWeek: () -> Void
    let open: (TodayDestination) -> Void
    @Binding var headerHeight: CGFloat

    /// The least room between the lines and the number.
    private static let overNumber: CGFloat = 14

    var body: some View {
        ZStack(alignment: .topLeading) {
            VStack(spacing: 0) {
                VStack(spacing: 0) {
                    row.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { rowHeight = $0 }
                    heading.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headingHeight = $0 }
                        .frame(maxHeight: .infinity)
                }.frame(height: max(0, layout.numberTop - Self.overNumber)).padding(.bottom, Self.overNumber)
                    .accessibilityElement(children: .contain).accessibilitySortPriority(1)
                number.frame(height: layout.numberHeight).accessibilitySortPriority(2)
            }
            if header.goalText != nil {
                GoalTap(scroll: scroll) { open(.goal) }.position(layout.goal)
            } else if header.age == nil, corner != .setUp {
                Button { open(.profile) } label: {
                    ClimbCapsule { Text("Set up profile") }.minimumTapTarget()
                }.buttonStyle(.plain).position(x: layout.size.width / 2, y: layout.goal.y)
            }
        }
        .frame(width: layout.size.width, height: max(0, layout.panelTop), alignment: .topLeading)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .onChange(of: rowHeight + headingHeight, initial: true) { _, height in headerHeight = height + Self.overNumber }
        .accessibilityElement(children: .contain)
    }
    @State private var rowHeight: CGFloat = 0
    @State private var headingHeight: CGFloat = 0

    // MARK: The top row

    private var row: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Space.x12) { cornerItem(short: false); Spacer(minLength: 0); week(short: false) }
            HStack(spacing: Space.x12) { cornerItem(short: false); Spacer(minLength: 0); week(short: true) }
            HStack(spacing: Space.x12) { cornerItem(short: true); Spacer(minLength: 0); week(short: true) }
        }.font(.subheadline.weight(.semibold)).foregroundStyle(RunStyle.primaryText).lineLimit(1)
            .frame(minHeight: 36).padding(.horizontal, Space.x24)
    }

    @ViewBuilder private func cornerItem(short: Bool) -> some View {
        switch corner {
        case .sample:
            Button { open(.about) } label: {
                ClimbCapsule { Text(short ? "Make it yours" : "Sample journey · Make it yours") }.minimumTapTarget()
            }.buttonStyle(.plain).accessibilityLabel("Sample journey. Make it yours")
        case .setUp:
            Button { open(.profile) } label: { ClimbCapsule { Text("Set up profile") }.minimumTapTarget() }
                .buttonStyle(.plain).accessibilityIdentifier("today.setUpProfile")
        case .checkIn:
            Button { open(.checkIn) } label: { ClimbCapsule { Text("Weekly check-in") }.minimumTapTarget() }
                .buttonStyle(.plain).accessibilityIdentifier("today.weeklyCheckIn")
        case .date:
            Text(header.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
        }
    }

    @ViewBuilder private func week(short: Bool) -> some View {
        if let sessions = header.sessions, sessions.planned > 0 {
            Button(action: showWeek) {
                HStack(spacing: Space.x8) {
                    HStack(spacing: 3) {
                        ForEach(0..<sessions.planned, id: \.self) { index in
                            RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                                .fill(index < sessions.done ? AnyShapeStyle(RunStyle.orange) : AnyShapeStyle(.white.opacity(0.32)))
                                .frame(width: 6, height: 14)
                                // The logo's lean.
                                .transformEffect(CGAffineTransform(a: 1, b: 0, c: -tan(14 * .pi / 180), d: 1,
                                                                   tx: 7 * tan(14 * .pi / 180), ty: 0))
                        }
                    }.accessibilityHidden(true)
                    Text(short ? "\(sessions.done) of \(sessions.planned)" : sessions.week).fixedSize()
                    Image(systemName: "chevron.down").font(.caption2.bold()).accessibilityHidden(true)
                }.minimumTapTarget()
            }.buttonStyle(.plain).accessibilityLabel("\(sessions.text) this week").accessibilityHint("Shows This week")
        }
    }

    // MARK: Over the number

    private var heading: some View {
        VStack(spacing: 3) {
            Text(header.isProfileEstimate && header.age != nil ? "Cardio age · profile estimate" : "Cardio age")
                .font(RunType.headline).foregroundStyle(RunStyle.primaryText).accessibilityHidden(true)
            secondLine.font(.subheadline)
        }.multilineTextAlignment(.center).lineLimit(1).minimumScaleFactor(0.75).fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, Space.x24)
            .shadow(color: .black.opacity(0.45), radius: 6)
            .frame(maxWidth: .infinity)
    }

    @ViewBuilder private var secondLine: some View {
        if let milestone = header.milestone {
            textButton("A milestone to celebrate", symbol: "party.popper") { open(.milestone(milestone)) }
        } else if header.age == nil {
            Text("Complete your profile for an estimate").foregroundStyle(RunStyle.primaryText).accessibilityHidden(true)
        } else if header.isProfileEstimate {
            textButton("Get your measured number") { open(.fitness) }.accessibilityIdentifier("today.measuredNumber")
        } else if let comparison = header.comparison {
            Text(comparison.text).foregroundStyle(RunStyle.primaryText).accessibilityHidden(true)
        }
    }
    private func textButton(_ title: String, symbol: String = "chevron.right", action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: Space.x4) {
                if symbol != "chevron.right" { Image(systemName: symbol).accessibilityHidden(true) }
                Text(title)
                Image(systemName: "chevron.right").font(.caption2.weight(.bold)).accessibilityHidden(true)
            }.fontWeight(.semibold).foregroundStyle(RunStyle.primaryText).minimumTapTarget()
        }.buttonStyle(.plain)
    }

    /// The tap area over the number in the scene, and what VoiceOver reads for all of it.
    private var number: some View {
        Button { open(.fitness) } label: {
            Color.clear.contentShape(Rectangle())
        }.buttonStyle(.plain).padding(.horizontal, 48)
            .accessibilityLabel(TodayReading.spokenAge(header.age, comparison: header.comparison,
                                                       isEstimate: header.isProfileEstimate, goal: header.goalText))
            .accessibilityHint("View fitness details")
            .accessibilityActions { if header.goalText != nil { Button("Change goal") { open(.goal) } } }
    }
}

/// The goal label is drawn in the scene, which stays still behind the page, so its tap area stays too.
private struct GoalTap: View {
    let scroll: ClimbScroll
    let action: () -> Void
    var body: some View {
        Button(action: action) { Color.clear.frame(width: 104, height: 44).contentShape(Rectangle()) }
            .buttonStyle(.plain).accessibilityHidden(true).offset(y: scroll.offset)
    }
}

/// Everything Today opens.
enum TodayDestination {
    case workout, profile, goal, fitness, options, history, about, checkIn, symptoms
    case day(Date), milestone(FitnessMilestone)
    case summary(WorkoutRecord), again(WorkoutRecord)
}
