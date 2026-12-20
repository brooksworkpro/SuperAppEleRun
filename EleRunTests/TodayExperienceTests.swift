import SwiftUI
import Testing
@testable import EleRun

@MainActor @Suite enum TodayExperienceTests {
    typealias Week = TodayReading.Week

    @Test static func trailKeepsEveryPhaseAboveThePanel() throws {
        let plan = TodayTests.why(TodayTests.runner(from: 0, until: 4), 4).plan
        let trail = ClimbTrail.shared
        for rim in [392.0, 440, 510, 580, 690] {
            let fitted = ClimbLighting.planned(plan.phases).visible(above: rim)
            #expect(trail.point(at: fitted.start).y <= rim - 14 + 0.001)
            #expect(fitted.finish > fitted.start && fitted.finish < 1)
            #expect(fitted.stretches.last?.to == 1)
            #expect(fitted.stretches.last?.tint == .white)
            #expect(fitted.stretches.count == plan.phases.count + 1)
            for (phase, stretch) in zip(plan.phases, fitted.stretches) {
                let share = (stretch.to - stretch.from) / (fitted.finish - fitted.start)
                #expect(abs(share - phase.seconds / plan.totalSeconds) < 0.000001)
            }
            for fraction in [0.0, 0.25, 0.5, 0.99, 1] {
                let active = ClimbLighting.inProgress(plan.phases, progress: fraction).visible(above: rim)
                let point = try #require(active.marker)
                #expect(abs(point - fitted.start - (fitted.finish - fitted.start) * fraction) < 0.000001)
            }
            let done = ClimbLighting.done.visible(above: rim)
            let point = try #require(done.marker)
            #expect(abs(point - done.finish) < 0.01)
            #expect(ClimbLighting.unlit.visible(above: rim) == .unlit)
        }
    }

    @Test static func markerUsesActiveTimeAcrossAPause() throws {
        let start = TodayTests.day(4)
        let plan = TodayTests.why(TodayTests.runner(from: 0, until: 4), 4).plan
        var session = ActiveSession(startedAt: start, kind: .walkRun, accumulated: 447, plan: plan)
        #expect(ClimbLighting.runningInterval(session) == nil)
        let resume = start.addingTimeInterval(900)
        session.resumedAt = resume
        let interval = try #require(ClimbLighting.runningInterval(session))
        let light = ClimbLighting.inProgress(plan.phases, progress: 0.25).visible(above: 490)
        for seconds in [0.0, 1, 4, 30, 1000, 1800] {
            let date = resume.addingTimeInterval(seconds)
            let point = light.position(at: date, in: interval)
            let share = (point - light.start) / (light.finish - light.start)
            #expect(abs(share - session.elapsed(at: date) / session.totalSeconds) < 0.000001)
        }
    }

    @Test static func weekSeparatesSavedTimeFromPlannedTime() throws {
        var state = TodayTests.runner(from: 0, until: 4)
        state.workouts[0].effort = .vigorous
        TodayTests.add(&state, 0, share: 0.5)
        state.workouts[2].effort = .light
        TodayTests.add(&state, -1)
        TodayTests.add(&state, 7)
        let now = TodayTests.day(4)
        let plan = TrainingEngine.plan(state: state, at: now)
        let week = Week(state: state, today: .planned, plan: plan, upcoming: [], now: now)
        try #require(week.days.count == 7)
        #expect(week.days[0].workouts.count == 2)
        #expect(week.days[0].light == 15)
        #expect(week.days[4].isToday && week.days[4].scheduled == 30)
        #expect(week.days[4].minutes == 0)
        #expect(week.days[6].slot == .rest)
        #expect(week.sessions?.done == 2)
        #expect(week.active == 75)
        #expect(week.credit == 90)
        #expect(week.kilometers == 7.5)
        #expect(week.maximum == 45)
    }

    @Test static func scheduleHonorsHoldsChecksAndWeekBoundary() throws {
        var state = TodayTests.runner(from: 0, until: 0)
        let now = TodayTests.day(0)
        let end = MondayWeek.containing(now).end
        let ahead = UpcomingDays.list(state, nextCheck: TodayTests.day(1), before: end, now: now)
        #expect(ahead.count == 3)
        #expect(ahead.allSatisfy { $0.date < end })
        let plan = TrainingEngine.plan(state: state, at: now)
        func week(_ card: TodayCard) -> Week {
            Week(state: state, today: card, plan: plan, upcoming: ahead, now: now)
        }
        let scheduled = week(.planned)
        try #require(scheduled.days.count == 7)
        #expect(scheduled.days[2].slot == .check)
        #expect(scheduled.days[4].scheduled == 30)
        #expect(week(.inProgress).days.first?.slot == .active(30))
        #expect(week(.checkDue(now)).days.first?.slot == .check)
        #expect(week(.safetyHold).days.allSatisfy { $0.slot == .held })
        state.preferences?.planPaused = true
        #expect(week(.rest).sessions == nil)
        #expect(week(.rest).days.allSatisfy { $0.slot == .off })
        #expect(week(.inProgress).days.first?.slot == .active(30))
    }

    @Test static func briefUsesThePrescribedDurations() {
        let state = TodayTests.runner(from: 0, until: 4)
        let jog = TodayTests.why(state, 4).plan
        let count = jog.phases.filter { $0.resolvedKind == .jog }.count
        #expect(TodayReading.sessionFocus(jog) == "\(PlanPhasePresentation.duration(jog.jogSeconds)) across \(count) jogs")
        let walk = TrainingEngine.plan(state: state, at: TodayTests.day(4), kind: .walk)
        #expect(TodayReading.sessionFocus(walk) == "\(PlanPhasePresentation.duration(walk.mainSeconds)) steady walking")
    }

    /// The same SwiftUI layers as Today, with decoded assets and a solid panel
    /// so this check needs neither a live journal nor a window on screen.
    @Test static func todayLayouts() async throws {
        let state = TodayTests.runner(from: 0, until: 4)
        let (plan, why) = TodayTests.why(state, 4)
        let goals = CardioGoals(cardioAge: 48, realAge: 42, chosen: nil)
        let goal = TodayReading.goal(goals)
        let week = Week(state: state, today: .planned, plan: plan, upcoming: [], now: TodayTests.day(4))
        for (hour, name) in [(18, "Today"), (12, "Compact"), (8, "Climb"), (21, "Night")] {
            let now = TodayTests.day(4, hour: hour)
            let time = ClimbTime.at(now)
            let width: CGFloat = hour == 12 ? 375 : 402
            let height: CGFloat = hour == 12 ? 618 : 790
            let status: CGFloat = hour == 12 ? 20 : 56
            let header = TodayTop.Header(age: 48, isProfileEstimate: false,
                                         comparison: CardioComparison(cardioAge: 48, realAge: 42), goalText: goal,
                                         milestone: nil, sessions: week.sessions, date: now)
            let running = hour == 8
            let start = now.addingTimeInterval(-plan.totalSeconds * 0.58)
            let session = ActiveSession(startedAt: start, kind: .walkRun, resumedAt: start, plan: plan,
                                        options: WorkoutOptions(mode: .outdoor))
            let panel = TodaySessionContent(why: why, active: running, mode: .outdoor, showsWhy: .constant(false), open: { _ in }) {
                if running {
                    TodayActiveBrief(session: session, date: now)
                } else {
                    TodaySessionBrief(plan: plan, now: now) { }
                }
            }.climbPanel(solid: true).padding(.horizontal, Space.x12).frame(width: width)
            let measured = try #require(ImageRenderer(content: panel).uiImage)
            let layout = ClimbLayout(size: CGSize(width: width, height: height - status), statusBar: status,
                                     panel: measured.size.height, header: 96)
            let rim = (layout.panelTop + status + layout.lift) / layout.scale
            let lightPlan = running ? ClimbLighting.inProgress(session.phases, progress: session.elapsed(at: now) / session.totalSeconds)
                : ClimbLighting.planned(plan.phases)
            let fitted = lightPlan.visible(above: rim)
            let scene = ClimbScene(time: time, age: 48, lighting: fitted, goal: goal)
            let pictures = await ClimbPictures.decode(time)
            let light = await ClimbLight.image(scene.recipe(fitted))
            try #require(pictures != nil && light != nil)
            let page = VStack(spacing: 0) {
                Color.clear.frame(height: status)
                TodayTop(header: header, layout: layout, corner: .date, scroll: ClimbScroll(),
                         showWeek: { }, open: { _ in }, headerHeight: .constant(96))
                panel
            }.padding(.bottom, ClimbLayout.gap)
                .background(alignment: .topLeading) {
                    scene.layers(scale: layout.scale, art: .init(shown: pictures, light: light))
                        .frame(width: width, height: 874 * layout.scale, alignment: .topLeading)
                        .compositingGroup().offset(y: -layout.lift)
                }.clipped()
            try snapshot(page, name: "EleRun-\(name)", width: width)
            if hour == 18 {
                try snapshot(panel.dynamicTypeSize(.accessibility3), name: "EleRun-Session-Large", width: width)
            }
        }
        let cards = VStack(spacing: Space.x12) {
            WeekActivityCard(week: week, units: .imperial) { _ in }
            TodayGoalSteps(goals: goals, age: 48, isEstimate: false).climbPanel(solid: true)
        }.padding(Space.x12)
        try snapshot(cards, name: "EleRun-Week", width: 375)
        try snapshot(cards.dynamicTypeSize(.accessibility3), name: "EleRun-Week-Large", width: 375)
    }

    private static func snapshot(_ view: some View, name: String, width: CGFloat) throws {
        let content = view.frame(width: width).fixedSize(horizontal: false, vertical: true)
            .emberScreen().environment(\.colorScheme, .dark)
        let renderer = ImageRenderer(content: content)
        renderer.scale = 2
        let image = try #require(renderer.uiImage)
        #expect(image.size.width == width)
        let png = try #require(image.pngData())
        Attachment.record(png, named: "\(name).png")
    }
}
