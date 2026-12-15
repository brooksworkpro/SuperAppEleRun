import Foundation
import Testing
@testable import EleRun

/// What the Home Screen widget shows on each of the next 4 weeks, and the one file it reads.
/// In memory, apart from a file in a throwaway folder.
@MainActor @Suite enum WidgetTests {
    typealias Days = ReminderTests
    static let morning = Days.morning // Monday, November 30, 2026

    static func snapshot(_ state: SavedState, cardioAge: Double? = 51, isEstimate: Bool = false,
                         nextCheck: Date? = nil, now: Date = morning) -> WidgetSnapshot? {
        WidgetSnapshot(state: state, upcoming: UpcomingDays.list(state, nextCheck: nextCheck, now: now),
                       cardioAge: cardioAge, isEstimate: isEstimate, nextCheck: nextCheck, now: now)
    }
    static let wednesday = Days.date(2026, 12, 2)

    @Test static func eachMidnightChangesTheDay() throws {
        let widget = try #require(snapshot(Days.runner()))
        let changes = widget.changes(from: morning)
        // Now, then 28 midnights: 27 planned ones and the one that asks to open the app.
        #expect(changes.count == 29 && changes.first == morning)
        #expect(changes.dropFirst().elementsEqual((1...28).map { TodayTests.calendar.date(byAdding: .day, value: $0, to: Days.monday)! }))
        #expect(widget.state(on: changes[0]) == .session(name: "Walk & jog", minutes: 30))
        #expect(widget.state(on: changes[1]) == .rest(next: wednesday))
        #expect(widget.state(on: changes[2]) == .session(name: "Walk & jog", minutes: 30))
        #expect(widget.state(on: Days.date(2026, 12, 1, 23, 59)) == .rest(next: wednesday))
        // Sunday of the 4th week is the last day; there's no session left to name after Friday.
        #expect(widget.state(on: changes[27]) == .rest(next: nil))
        #expect(widget.state(on: changes[28]) == .openApp)
        // The clock was set back, or a file from a restored phone.
        #expect(widget.state(on: Days.date(2026, 11, 29)) == .openApp)
        #expect(widget.state(on: Days.date(2027, 3, 1)) == .openApp)
        #expect(widget.changes(from: Days.date(2027, 3, 1)).count == 1)
    }

    @Test static func everyState() throws {
        // Done today, on a planned day and on a rest day; gone the next day.
        var state = Days.runner()
        state.workouts = [WorkoutRecord(date: morning, title: "Walk & jog", seconds: 1800, effort: .moderate)]
        var widget = try #require(snapshot(state))
        #expect(widget.state(on: morning) == .done(next: wednesday))
        #expect(widget.state(on: wednesday) == .session(name: "Walk & jog", minutes: 30))
        let tuesday = Days.date(2026, 12, 1, 9)
        state.workouts[0].date = tuesday
        #expect(snapshot(state, now: tuesday)?.state(on: tuesday) == .done(next: wednesday))

        // A workout under way, until the day ends.
        state = Days.runner()
        state.activeSession = ActiveSession(startedAt: morning, kind: .walkRun, resumedAt: morning, goalMinutes: 30)
        widget = try #require(snapshot(state))
        #expect(widget.state(on: morning) == .underway)
        #expect(widget.state(on: tuesday) == .rest(next: wednesday))

        // Paused: a workout done anyway still counts today.
        state = Days.runner()
        state.preferences?.planPaused = true
        widget = try #require(snapshot(state))
        #expect(widget.state(on: morning) == .paused && widget.state(on: wednesday) == .paused && widget.days.isEmpty)
        state.workouts = [WorkoutRecord(date: morning, title: "Walk & jog", seconds: 1800, effort: .moderate)]
        widget = try #require(snapshot(state))
        #expect(widget.state(on: morning) == .done(next: nil) && widget.state(on: wednesday) == .paused)

        // A safety hold comes before everything.
        state.checkIns = [WeeklyCheckIn(date: Days.monday, energy: 4, recovery: "Okay", restingHR: 62,
                                        warningSymptoms: true, note: "", overall: 4)]
        widget = try #require(snapshot(state, nextCheck: Days.date(2026, 11, 20)))
        #expect(widget.state(on: morning) == .safetyHold && widget.state(on: wednesday) == .safetyHold)
        #expect(widget.check(on: morning) == nil)

        // Sample data has no file.
        state = Days.runner()
        state.isDemo = true
        #expect(snapshot(state) == nil)
    }

    @Test static func onlySessionsOpenTheWorkout() {
        #expect(WidgetState.session(name: "Easy walk", minutes: 20).link.absoluteString == "elerun://workout")
        #expect(WidgetState.underway.link.absoluteString == "elerun://workout")
        for state in [WidgetState.rest(next: nil), .done(next: nil), .paused, .safetyHold, .openApp] {
            #expect(state.link.absoluteString == "elerun://today")
        }
    }

    @Test static func sameDaysAsThePlan() throws {
        let state = TodayTests.runner(from: -21, until: 0, level: .twentyMinutes, minutes: 45)
        let widget = try #require(snapshot(state))
        for day in widget.days {
            let date = try #require(WidgetSnapshot.date(day.day))
            let plan = TrainingEngine.plan(state: state, at: date)
            #expect(day.name == WorkoutKind.displayName(plan.title) && day.minutes == plan.minutes)
        }
        #expect(!widget.days.isEmpty)
    }

    @Test static func cardioAgeAndCheck() throws {
        let due = Days.date(2026, 12, 9, 15)
        let widget = try #require(snapshot(Days.runner(), cardioAge: 24.2, nextCheck: due))
        #expect(widget.cardioAge == "≤25" && !widget.isEstimate)
        #expect(widget.check(on: morning) == .on(Days.date(2026, 12, 9)))
        #expect(widget.check(on: Days.date(2026, 12, 9)) == .due)
        let estimate = try #require(snapshot(Days.runner(), cardioAge: 50.6, isEstimate: true))
        #expect(estimate.cardioAge == "51" && estimate.isEstimate && estimate.check(on: morning) == nil)
    }

    @Test static func anotherTimeZoneKeepsTheDays() throws {
        let tokyo = try #require(TimeZone(identifier: "Asia/Tokyo")), chicago = try #require(TimeZone(identifier: "America/Chicago"))
        let widget = try #require(snapshot(Days.runner()))
        // 8 AM on Wednesday, December 2, wherever the phone is.
        for zone in [tokyo, chicago] {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = zone
            let breakfast = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 2, hour: 8)))
            #expect(widget.state(on: breakfast, timeZone: zone) == .session(name: "Walk & jog", minutes: 30))
            let midnights = widget.changes(from: breakfast, calendar: calendar).dropFirst()
            #expect(midnights.map { calendar.component(.hour, from: $0) } == Array(repeating: 0, count: midnights.count))
        }
    }

    @Test static func fileHoldsOnlyWhatTheWidgetShows() throws {
        let widget = try #require(snapshot(Days.runner(), nextCheck: Days.date(2026, 12, 9)))
        let data = try JSONEncoder().encode(widget)
        let file = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        // A new field here means new data outside the app's own folder: check it belongs.
        #expect(Set(file.keys).isSubset(of: ["firstDay", "lastDay", "days", "stop", "today", "cardioAge", "isEstimate", "nextCheck", "colors"]))
        let day = try #require((file["days"] as? [[String: Any]])?.first)
        #expect(Set(day.keys) == ["day", "name", "minutes"])
        #expect(try JSONDecoder().decode(WidgetSnapshot.self, from: data) == widget)
    }

    final class Reloads: @unchecked Sendable {
        private let lock = NSLock()
        private var value = 0
        var count: Int { lock.withLock { value } }
        func add() { lock.withLock { value += 1 } }
    }

    @Test static func reloadsOnlyWhenTheFileChanges() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "EleRun/widget-v1.json"), reloads = Reloads()
        func file() -> WidgetFile { WidgetFile(url: url) { reloads.add() } }
        let monday = try #require(snapshot(Days.runner()))

        var widget = file()
        widget.update(monday)
        widget.update(monday)
        await widget.settled()
        #expect(reloads.count == 1)
        // A new launch with the same plan writes nothing.
        widget = file()
        widget.update(monday)
        await widget.settled()
        #expect(reloads.count == 1)
        #expect(try JSONDecoder().decode(WidgetSnapshot.self, from: Data(contentsOf: url)) == monday)
        widget.update(try #require(snapshot(Days.runner(days: [2, 5]))))
        await widget.settled()
        #expect(reloads.count == 2)
        // Erase all data, and sample data, delete it.
        widget.update(nil)
        widget.update(nil)
        await widget.settled()
        #expect(reloads.count == 3 && !FileManager.default.fileExists(atPath: url.path))
        widget = file()
        widget.update(nil)
        await widget.settled()
        #expect(reloads.count == 3)
    }

    @Test static func colorwaysStayReadable() {
        for colorway in AppColorway.all {
            let colors = BrandPalette.widgetColors(colorway.name)
            #expect(colors.accent == colorway.hex)
            for text in [colors.accentText, colors.secondaryText] {
                #expect(Contrast.ratio(text, 0x121214) >= 4.5, "\(colorway.name)")
            }
        }
        #expect(BrandPalette.widgetColors("Ember") == .ember)
    }

    @Test static func shortcutOpensOnce() {
        let request = StartRequest()
        #expect(!request.take())
        request.ask()
        #expect(request.take())
        #expect(!request.take())
    }
}
