import Foundation
import Testing
import SwiftUI
@testable import EleRun

@MainActor @Suite enum SessionCoachingTests {
    private static func preview(_ state: SavedState, on offset: Int) throws -> NextSessionPreview {
        let saved = try #require(state.workouts.last)
        return try #require(NextSessionPreview(after: saved, state: state, now: TodayTests.day(offset, hour: 12)))
    }

    @Test static func secondFinishShowsTheNextScheduledPrescription() throws {
        let state = TodayTests.runner(from: 0, until: 4)
        let next = try preview(state, on: 2)
        #expect(Calendar.current.isDate(next.day.date, inSameDayAs: TodayTests.day(4)))
        #expect(next.plan == TrainingEngine.plan(state: state, at: next.day.date))
        let change = try #require(next.coaching.change)
        #expect(change.metric == .jogging)
        #expect(change.before == state.workouts.last?.training?.plan?.jogSeconds)
        #expect(change.after == next.plan.jogSeconds)
        #expect(change.after > change.before)
    }

    @Test static func skippedRatingCountsWithoutInventingFeedback() throws {
        let state = TodayTests.runner(from: 0, until: 1, feeling: nil)
        let next = try preview(state, on: 0)
        #expect(next.coaching.change == nil)
        #expect(next.coaching.reason.hasPrefix("1 of 2"))
    }

    @Test static func hardHoldsAndTooMuchEases() throws {
        var state = TodayTests.runner(from: 0, until: 1)
        TodayTests.add(&state, 2, feeling: .hard)
        let held = try preview(state, on: 2)
        #expect(held.plan.adjustment == .hold)
        #expect(held.coaching.change == nil)
        #expect(held.coaching.reason.contains("Hard"))
        state.workouts[1].training?.feeling = .tooMuch
        let easier = try preview(state, on: 2)
        let change = try #require(easier.coaching.change)
        #expect(easier.plan.adjustment == .easier)
        #expect(easier.coaching.reason.contains("Too much"))
        #expect(change.after < change.before)
    }

    @Test static func earlyStopComparesPlansInsteadOfTimeRecorded() throws {
        var state = TodayTests.runner(from: 0, until: 0)
        state.preferences?.preferredWorkout = .walk
        let saved = TodayTests.add(&state, 0, kind: .walk, share: 0.5)
        let next = try preview(state, on: 0)
        let change = try #require(next.coaching.change)
        #expect(change.metric == .duration)
        #expect(change.before == saved.training?.plan?.totalSeconds)
        #expect(change.after < change.before && change.after > saved.seconds)
        #expect(next.coaching.reason.contains("early"))
    }

    @Test static func equalJogTotalsCanStillChangeTheLongestJog() throws {
        let state = TodayTests.runner(from: 0, until: 1)
        let original = try #require(state.workouts.first?.training?.plan)
        let jogs = original.phases.filter { $0.resolvedKind == .jog }
        try #require(jogs.count >= 2)
        var next = original
        next.phases = next.phases.map { phase in
            let shift = phase.id == jogs[0].id ? 10.0 : phase.id == jogs[1].id ? -10.0 : 0
            return WorkoutPhase(id: phase.id, title: phase.title, seconds: phase.seconds + shift,
                                cue: phase.cue, kind: phase.kind)
        }
        #expect(original.jogSeconds == next.jogSeconds)
        let change = try #require(SessionCoaching.Change(original, next))
        #expect(change.metric == .longest)
        #expect(change.difference == 10)
        #expect(SessionCoaching.Change(original, original) == nil)
    }

    @Test static func noComparisonAcrossRestartOrWorkoutType() throws {
        var state = TodayTests.runner(from: 0, until: 4)
        state.preferences?.startingJog = StartingJog(level: .notYet, setAt: TodayTests.day(2, hour: 10))
        let restarted = try preview(state, on: 2)
        #expect(restarted.coaching.change == nil)
        state.preferences?.preferredWorkout = .walk
        state.profile.sessionMinutes = 45
        let walk = try preview(state, on: 2)
        #expect(walk.coaching.change == nil)
    }

    @Test static func aDifferentSaveCannotTakeCreditForEarlierJogging() throws {
        var state = TodayTests.runner(from: 0, until: 4)
        let saved = TodayTests.add(&state, 4, kind: .walk)
        let next = try #require(NextSessionPreview(after: saved, state: state, nextCheck: TodayTests.day(6),
                                                   now: TodayTests.day(4, hour: 12)))
        #expect(next.day.checkDue)
        #expect(next.plan.configuration?.kind == .walkRun)
        #expect(next.coaching.change == nil)
    }

    @Test static func hardEffortsUseTheirOwnCue() throws {
        let state = TodayTests.runner(from: 0, until: 4)
        for kind in [WorkoutKind.walk, .walkRun] {
            var plan = TrainingEngine.plan(state: state, at: TodayTests.day(4), kind: kind)
            plan.phases = try #require(CardioPlanner.intervalPhases(kind: kind, main: 1200, jogCap: nil))
            let coaching = SessionCoaching(plan, state: state, at: TodayTests.day(4))
            let firstEffort = plan.phases.first(where: \.isHard)
            let effort = try #require(firstEffort)
            #expect(coaching.effortCue == effort.cue)
            #expect(coaching.change == nil)
        }
    }

    @Test static func skipsOldManualAndStoppedPlans() throws {
        var state = TodayTests.runner(from: 0, until: 4)
        let saved = try #require(state.workouts.last)
        let now = TodayTests.day(2, hour: 12)
        var manual = saved
        manual.training = nil
        #expect(NextSessionPreview(after: manual, state: state, now: now) == nil)
        #expect(NextSessionPreview(after: saved, state: state, now: TodayTests.day(3)) == nil)
        state.isDemo = true
        #expect(NextSessionPreview(after: saved, state: state, now: now) == nil)
        state.isDemo = false
        state.preferences?.planPaused = true
        #expect(NextSessionPreview(after: saved, state: state, now: now) == nil)
        state.preferences?.planPaused = false
        state.checkIns = [WeeklyCheckIn(date: now, energy: 4, recovery: "Good", restingHR: 62,
                                       warningSymptoms: true, note: "")]
        #expect(NextSessionPreview(after: saved, state: state, now: now) == nil)
    }

    @Test static func previewGrowsForAccessibilityText() throws {
        let state = TodayTests.runner(from: 0, until: 4)
        let next = try preview(state, on: 2)
        func render(_ size: DynamicTypeSize, name: String) throws -> CGFloat {
            let view = NextSessionCard(preview: next)
                .padding(20).frame(width: 375).emberScreen()
                .environment(\.colorScheme, .dark).dynamicTypeSize(size)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 2
            let image = try #require(renderer.uiImage)
            #expect(image.size.width == 375)
            let png = try #require(image.pngData())
            Attachment.record(png, named: name + ".png")
            return image.size.height
        }
        let standard = try render(.large, name: "EleRun-Up-Next")
        let enlarged = try render(.accessibility3, name: "EleRun-Up-Next-Large")
        #expect(enlarged > standard)
    }
}
