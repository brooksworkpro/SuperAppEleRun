import Foundation
import SwiftUI
import Testing
@testable import EleRun

/// Today's climb: the sky by the clock, how the trail is lit, and what the top of Today says.
/// The shares and strengths are written out here, so a changed number fails.
@MainActor @Suite enum ClimbTests {
    @Test static func expeditionChoicesRestoreOldAndNewPreferences() throws {
        let encoder = JSONEncoder()
        let decoder = JSONDecoder()
        var old = RunnerPreferences()
        old.expeditionLamp = ExpeditionPeak.arthur.id
        var restored = try decoder.decode(RunnerPreferences.self, from: encoder.encode(old))
        #expect(restored.expeditionMeasure == nil)
        #expect(restored.lamp(for: .elevation) == ExpeditionPeak.arthur.id)
        #expect(restored.lamp(for: .time) == nil)
        restored.expeditionMeasure = .time
        restored.expeditionGoal = ExpeditionPeak.fuji.id
        restored.timeLamp = ExpeditionPeak.primrose.id
        let backup = try encoder.encode(restored)
        let copy = try decoder.decode(RunnerPreferences.self, from: backup)
        #expect(copy.expeditionMeasure == .time)
        #expect(copy.expeditionGoal == ExpeditionPeak.fuji.id)
        #expect(copy.lamp(for: .elevation) == ExpeditionPeak.arthur.id)
        #expect(copy.lamp(for: .time) == ExpeditionPeak.primrose.id)
    }

    @Test static func allVirtualSummitsRenderAtExportSize() throws {
        for measure in ExpeditionMeasure.allCases {
            for peak in ExpeditionPeak.allCases {
                let units: RunUnits = peak.position.isMultiple(of: 2) ? .metric : .imperial
                let poster = ExpeditionPostcard(peak: peak, units: units, measure: measure)
                let bitmap = try #require(poster.render())
                #expect(bitmap.width == 1080)
                #expect(bitmap.height == 1350)
            }
        }
    }

    @Test static func postcardsRenderAtExportSize() async throws {
        let workout = ElevationExperienceChecks.run(meters: 5020, seconds: 1820)
        for (range, sky) in zip(MountainRange.allCases, ClimbTime.allCases) {
            let art = await ClimbPictures.decode(sky, width: 1080)
            let pair = try #require(art)
            let data = try #require(ClimbCardData(workout, units: .metric, includeDistance: sky != .day))
            let card = ClimbPostcard(data: data, range: range, time: sky, sky: Image(uiImage: pair.sky),
                                     mountain: Image(uiImage: pair.mountain))
            let exported = try #require(card.render()?.cgImage)
            #expect(exported.width == 1080)
            #expect(exported.height == 1350)
        }
    }

    // MARK: The sky

    @Test static func timeOfDayByHour() {
        let expected: [ClimbTime] = Array(repeating: .night, count: 5) + Array(repeating: .morning, count: 6)
            + Array(repeating: .day, count: 6) + Array(repeating: .evening, count: 4) + Array(repeating: .night, count: 3)
        for hour in 0..<24 {
            #expect(ClimbTime.at(TodayTests.day(0, hour: hour)) == expected[hour], "\(hour):00")
            #expect(ClimbTime.at(TodayTests.day(0, hour: hour).addingTimeInterval(3_599)) == expected[hour], "\(hour):59")
        }
    }

    @Test static func nextSkyChange() {
        func next(_ hour: Int) -> Date { ClimbTime.nextChange(after: TodayTests.day(0, hour: hour).addingTimeInterval(60)) }
        #expect(next(3) == TodayTests.day(0, hour: 5))
        #expect(next(5) == TodayTests.day(0, hour: 11))
        #expect(next(12) == TodayTests.day(0, hour: 17))
        #expect(next(17) == TodayTests.day(0, hour: 21))
        #expect(next(22) == TodayTests.day(1, hour: 5))
    }

    // MARK: The trail

    @Test static func trailLoads() {
        let trail = ClimbTrail.shared
        #expect(trail.lead.count == 24 && trail.trail.count == 241)
        #expect(trail.space == [402, 874] && trail.litShare == 0.6 && trail.doneDotPoint == 142)
        #expect(trail.passes.map(\.width) == [7, 3, 1] && trail.passes.map(\.blur) == [22, 10, 3] && trail.passes.map(\.opacity) == [0.5, 0.75, 1])
        // It runs up from under the panel and ends on the summit.
        #expect(trail.lead.last == trail.trail.first && trail.trail.last == trail.summit)
        #expect(trail.point(at: 0) == trail.trail[0] && trail.point(at: 1) == trail.summit && trail.point(at: 0.5) == trail.trail[120])
        #expect(trail.lightWidth(at: 874) == 90 && trail.lightWidth(at: 300) == 5)
        #expect(abs(trail.lightWidth(at: 874 * 0.7) - 45) < 0.001)
    }

    private static func phase(_ id: Int, _ kind: PhaseKind, _ minutes: Double, hard: Bool = false) -> WorkoutPhase {
        WorkoutPhase(id: id, title: "", seconds: minutes * 60, cue: "", kind: kind, intensity: hard ? .hard : nil)
    }
    /// 5 warm-up, 4 × (1 jog, 1.5 walk), 5 cool-down.
    private static let session = [phase(0, .warmUp, 5)]
        + (0..<4).flatMap { [phase($0 * 2 + 1, .jog, 1), phase($0 * 2 + 2, .walk, 1.5)] } + [phase(9, .coolDown, 5)]
    private static func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 1e-9 }
    private static func gapless(_ stretches: [ClimbStretch]) -> Bool {
        near(stretches[0].from, 0) && near(stretches[stretches.count - 1].to, 1)
            && zip(stretches, stretches.dropFirst()).allSatisfy { near($0.to, $1.from) && $0.from < $0.to }
    }
    private static let ahead = ClimbStretch(from: 0.6, to: 1, tint: .white, strength: 0.36)

    @Test static func plannedSessionFillsSixtyPercentInOrder() {
        let lighting = ClimbLighting.planned(session)
        #expect(gapless(lighting.stretches) && lighting.stretches.last == ahead && lighting.marker == nil)
        let lit = lighting.stretches.dropLast()
        #expect(lit.map(\.tint) == [.warmUp, .jog, .walk, .jog, .walk, .jog, .walk, .jog, .walk, .warmUp])
        #expect(near(lit.reduce(0) { $0 + $1.to - $1.from }, 0.6))
        // Each phase as long as its share of the 20 minutes.
        for (stretch, phase) in zip(lit, session) { #expect(near(stretch.to - stretch.from, phase.seconds / 1_200 * 0.6)) }
        #expect(lit.allSatisfy { $0.strength == 1 })
        #expect(lighting.lead == ClimbStretch(tint: .warmUp, strength: 1))
    }

    @Test static func everyPlanAddsUp() {
        for minutes in [15, 20, 30, 45, 60] {
            for level in [JogLevel.oneToTwoMinutes, .twentyMinutes] {
                let state = TodayTests.runner(from: -14, until: 0, level: level, minutes: minutes)
                let phases = TrainingEngine.plan(state: state, at: TodayTests.day(0)).phases
                let lighting = ClimbLighting.planned(phases)
                #expect(gapless(lighting.stretches) && lighting.stretches.last == ahead)
                #expect(lighting.stretches.count == phases.count + 1)
            }
        }
        #expect(ClimbLighting.planned([]) == .unlit)
    }

    @Test static func easyPartsOfIntervalsAreDimmer() {
        let intervals = [phase(0, .warmUp, 5), phase(1, .jog, 4, hard: true), phase(2, .jog, 3), phase(3, .walk, 3), phase(4, .coolDown, 5)]
        #expect(ClimbLighting.planned(intervals).stretches.map(\.strength) == [1, 1, 0.45, 0.45, 1, 0.36])
    }

    @Test static func inProgressSplitsWhereItStands() {
        // 7 of 20 minutes: the warm-up, one jog and a minute of the first walk.
        let lighting = ClimbLighting.inProgress(session, progress: 7.0 / 20)
        #expect(gapless(lighting.stretches) && lighting.stretches.last == ahead)
        #expect(near(lighting.marker ?? 0, 0.6 * 7 / 20))
        for stretch in lighting.stretches.dropLast() {
            #expect(stretch.strength == (stretch.to <= lighting.marker! + 1e-9 ? 1 : 0.55))
        }
        #expect(lighting.stretches.prefix(4).map(\.tint) == [.warmUp, .jog, .walk, .walk])
        #expect(lighting.lead == ClimbStretch(tint: .warmUp, strength: 1))
        // The very start and the very end.
        let start = ClimbLighting.inProgress(session, progress: 0), end = ClimbLighting.inProgress(session, progress: 1.4)
        #expect(start.marker == 0 && start.stretches.dropLast().allSatisfy { $0.strength == 0.55 } && start.stretches.count == 11)
        #expect(end.marker == 0.6 && end.stretches.dropLast().allSatisfy { $0.strength == 1 } && end.stretches.count == 11)
    }

    @Test static func doneAndRest() {
        #expect(ClimbLighting.done.stretches == [ClimbStretch(from: 0, to: 0.6, tint: .jog, strength: 1), ahead])
        #expect(ClimbLighting.done.lead == ClimbStretch(tint: .jog, strength: 1))
        #expect(near(ClimbLighting.done.marker ?? 0, 142.0 / 240))
        let white = ClimbStretch(from: 0, to: 1, tint: .white, strength: 0.5)
        #expect(ClimbLighting.unlit == ClimbLighting(stretches: [white], lead: white, marker: nil))
    }

    @Test static func lightFillsOncePerSavedWorkout() {
        let first = UUID(), second = UUID()
        func key(_ workout: UUID?, _ isShowing: Bool) -> ClimbFill.Key { .init(workout: workout, isShowing: isShowing) }
        // Saved before EleRun opened: already lit.
        let fills = ClimbFills()
        #expect(fills.next(key(first, true), still: false) == .none)
        // Saved while it's open: waits for Today, runs once.
        #expect(fills.next(key(second, false), still: false) == .waiting)
        #expect(fills.next(key(second, true), still: false) == .running)
        #expect(fills.next(key(second, false), still: false) == .none && fills.next(key(second, true), still: false) == .none)
        // Reduce Motion or VoiceOver: lit from the start, and not replayed later.
        let quiet = ClimbFills()
        #expect(quiet.next(key(nil, true), still: true) == .none)
        #expect(quiet.next(key(first, true), still: true) == .none && quiet.next(key(first, true), still: false) == .none)
    }

    // MARK: The top of Today

    @Test static func topLeftSpot() {
        #expect(TodayReading.corner(isDemo: true, needsSetup: true, checkInDone: false) == .sample)
        #expect(TodayReading.corner(isDemo: false, needsSetup: true, checkInDone: false) == .setUp)
        #expect(TodayReading.corner(isDemo: false, needsSetup: false, checkInDone: false) == .checkIn)
        #expect(TodayReading.corner(isDemo: false, needsSetup: false, checkInDone: true) == .date)
    }

    @Test static func comparisonWording() {
        func text(_ age: Double) -> String { CardioComparison(cardioAge: age, realAge: 42).text }
        #expect(text(54) == "12 years above your age" && text(43.4) == "1 year above your age")
        #expect(text(42.4) == "Right at your age" && text(41.4) == "1 year younger than your age" && text(39) == "3 years younger than your age")
        #expect(TodayReading.spokenAge(54, comparison: .init(cardioAge: 54, realAge: 42), isEstimate: false, goal: "Goal 42")
                == "Cardio age 54, 12 years above your age. Goal 42.")
        #expect(TodayReading.spokenAge(42, comparison: .init(cardioAge: 42, realAge: 42), isEstimate: true, goal: nil)
                == "Cardio age 42, profile estimate, right at your age.")
        // The scale stops at ≤25 and 75+, which cover every age beyond them.
        func years(_ age: Double, _ real: Int) -> Int { CardioComparison(cardioAge: age, realAge: real).difference }
        #expect(years(25, 20) == 0 && years(75, 80) == 0)
        #expect(years(25, 30) == -5 && years(30, 20) == 10 && years(75, 60) == 15 && years(60, 80) == -20)
    }

    /// Digits only, with what shows of them centered on the summit at both ends of the range too.
    @Test static func numberIsCentered() {
        #expect(ClimbNumber.digits(25) == "25" && ClimbNumber.digits(19) == "25" && ClimbNumber.digits(75) == "75" && ClimbNumber.digits(82) == "75")
        #expect(ClimbNumber.digits(53.6) == "54" && ClimbNumber.digits(nil) == "?")
        let trail = ClimbTrail.shared
        for text in ["25", "41", "54", "75"] {
            let shown = ClimbGlyphs(text).path(in: CGRect(x: 0, y: 0, width: trail.space[0], height: trail.space[1])).boundingRect
            #expect(abs(shown.midX - trail.number.centerX) < 0.5, "\(text) is off center")
            #expect(abs(shown.minY - trail.number.top) < 4 && abs(shown.maxY - trail.number.bottom) < 4, "\(text) is off its height")
        }
    }

    /// The six things a fitness check can say, and the line over the number.
    @Test static func checkReveals() {
        var profile = RunnerProfile(name: "Sam", age: 42, referenceSex: .female, heightCM: 170, weightKG: 70, waistInches: 33, restingHR: 62, homeElevationM: 0)
        profile.ageSetAt = .now
        // For women, VO₂max 40, 38.4, 34.4 and 31.1 are cardio ages 35, 45, 55 and 65.
        func reading(from old: Double?, to new: Double, oldSource: String = "Lab test") -> CardioRevealReading? {
            let result = FitnessResult(date: .now.addingTimeInterval(-60), vo2max: new, source: "Lab test")
            let earlier = old.map { FitnessResult(date: .now.addingTimeInterval(-86_400 * 40), vo2max: $0, source: oldSource) }
            return CardioRevealReading(result: result, milestone: nil, history: [earlier, result].compactMap { $0 }, profile: profile,
                                       previousAge: 60, previousWasProfile: earlier == nil, referenceSex: .female)
        }
        func expect(_ reading: CardioRevealReading?, _ kind: CardioRevealReading.Kind, _ chip: String, over line: String) {
            #expect(reading?.kind == kind && reading?.chip == chip && reading?.previousLine == line)
        }
        expect(reading(from: 38.4, to: 40), .goalZone, "In your goal zone", over: "Was 45")
        expect(reading(from: nil, to: 34.4), .first, "Your first measured number", over: "Estimate 60")
        expect(reading(from: 31.1, to: 34.4, oldSource: "Watch"), .different, "New baseline · different test", over: "Was 65")
        expect(reading(from: 31.1, to: 34.4), .lower, "10 years younger than your last check", over: "Was 65")
        expect(reading(from: 34.4, to: 34.4), .steady, "About the same as your last check", over: "Was 55")
        expect(reading(from: 34.4, to: 31.1), .higher, "10 years higher than your last check", over: "Was 55")
    }

    /// The result screen credits the training only for a change the plan counts too.
    @Test static func aSmallChangeIsDayToDayVariation() {
        var profile = RunnerProfile(name: "Sam", age: 42, referenceSex: .female, heightCM: 170, weightKG: 70, waistInches: 33, restingHR: 62, homeElevationM: 0)
        profile.ageSetAt = .now
        func walk(daysAgo: Double, vo2max: Double) -> FitnessResult {
            let test = FieldTestPerformance(kind: .rockport, age: 42, maleStudyGroup: false, weightKG: 70,
                                            elapsedSeconds: 900, measuredMeters: 1609.344, finishPulse: 140)
            return FitnessResult(date: .now.addingTimeInterval(-86_400 * daysAgo), vo2max: vo2max, source: test.sourceKey, fieldTest: test)
        }
        func detail(from old: Double, to new: Double) -> String? {
            let result = walk(daysAgo: 0.01, vo2max: new)
            return CardioRevealReading(result: result, milestone: nil, history: [walk(daysAgo: 35, vo2max: old), result], profile: profile,
                                       previousAge: nil, previousWasProfile: false, referenceSex: .female)?.detail
        }
        #expect(detail(from: 34.4, to: 34.4 + FitnessChecks.margin(.rockport) - 0.1) == "Within normal day-to-day variation for this check.")
        #expect(detail(from: 34.4, to: 34.4 + FitnessChecks.margin(.rockport)) == "Your training is moving the number.")
    }

    @Test static func restDayShowsTheNextSession() {
        // Tuesday, December 1, 2026, for a Monday, Wednesday, Friday runner.
        func next(_ state: SavedState, _ offset: Int) -> String {
            TodayReading.next(UpcomingDays.list(state, limit: 1, now: TodayTests.day(offset)).first)
        }
        var state = ReminderTests.runner()
        #expect(next(state, 1) == "Next: Walk & jog, Wednesday" && next(state, 3) == "Next: Walk & jog, Friday")
        #expect(next(state, 5) == "Next: Walk & jog, Monday")
        #expect(UpcomingDays.list(state, limit: 1, now: TodayTests.day(1)) == Array(UpcomingDays.list(state, now: TodayTests.day(1)).prefix(1)))
        state.preferences?.planPaused = true
        #expect(next(state, 1) == "No workout planned today.")
    }
}

@Suite struct ClimbWindowTests {
    /// Every upright iPhone fills its width with the scene, however short it is.
    @Test(arguments: [CGSize(width: 320, height: 465), CGSize(width: 375, height: 564), CGSize(width: 402, height: 732),
                      CGSize(width: 440, height: 811), CGSize(width: 382, height: 678)])
    func anUprightPhoneFillsItsWidth(_ size: CGSize) {
        let layout = ClimbLayout(size: size, statusBar: 20, panel: 230, header: 96)
        #expect(layout.width == size.width && layout.x == 0)
        #expect(layout.scale == size.width / 402)
        #expect(layout.goal.x == 289 * layout.scale)
    }

    /// iPhone Duo, open: wider than it's tall. The number, the goal and the panel still fit, in the middle.
    @Test func aWideWindowKeepsThePanelOnScreen() {
        let size = CGSize(width: 867, height: 649)
        let layout = ClimbLayout(size: size, statusBar: 0, leading: 12, panel: 230, header: 96)
        #expect(layout.panelTop + 230 + ClimbLayout.gap <= size.height + 0.5, "Today's panel is above the bottom edge")
        #expect(layout.goal.y + 14 < layout.panelTop, "The goal is above the panel")
        #expect(layout.numberTop >= 96, "The lines over the number have their room")
        #expect(abs(layout.x - 12 + layout.width / 2 - size.width / 2) < 0.5, "The scene is centered on the page")
        #expect(layout.x > 12 && layout.width < size.width)
    }
}
