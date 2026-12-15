import Foundation
import Testing
@testable import EleRun

/// The planned days ahead, and the reminders made from them. In memory: a stand-in for iOS
/// and throwaway defaults, so nothing is ever scheduled or asked.
@MainActor @Suite enum ReminderTests {
    static let calendar = Calendar.current
    static func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0,
                     in calendar: Calendar = .current) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }
    /// Monday, November 30, 2026.
    static let monday = date(2026, 11, 30)
    static let morning = date(2026, 11, 30, 6)

    /// A Monday, Wednesday, Friday runner with no workouts yet.
    static func runner(days: [Int] = [2, 4, 6]) -> SavedState {
        var profile = RunnerProfile(name: "Sam", age: 42, referenceSex: .female, heightCM: 170, weightKG: 70,
                                    waistInches: 33, restingHR: 62, homeElevationM: 0)
        profile.runDays = days
        profile.sessionMinutes = 30
        var state = SavedState(profile: profile)
        state.preferences = RunnerPreferences()
        return state
    }
    static func offsets(_ days: [UpcomingDay]) -> [Int] {
        days.map { calendar.dateComponents([.day], from: monday, to: $0.date).day! }
    }
    static func list(_ state: SavedState, nextCheck: Date? = nil, now: Date = morning) -> [UpcomingDay] {
        UpcomingDays.list(state, nextCheck: nextCheck, now: now)
    }

    // MARK: Days ahead

    @Test static func plannedDaysOnly() {
        let days = list(runner())
        #expect(offsets(days) == [0, 2, 4, 7, 9, 11, 14, 16, 18, 21, 23, 25])
        #expect(days.allSatisfy { $0.name == "Walk & jog" && $0.minutes == 30 && !$0.checkDue })
        // Rest day today: the next planned day comes first.
        #expect(offsets(list(runner(), now: date(2026, 12, 1, 6))).first == 2)
    }

    @Test static func fourWeeksAtMost() {
        let days = list(runner(days: Array(1...7)))
        #expect(days.count == 28 && offsets(days) == Array(0..<28))
        #expect(Reminder.all(for: days, minuteOfDay: 480, now: morning).count == 28)
        #expect(list(runner(days: [])).isEmpty)
    }

    @Test static func namesAndMinutesMatchPlan() {
        // With a real history, each day reads the way the Plan tab shows it.
        var state = TodayTests.runner(from: -21, until: 0, level: .twentyMinutes, minutes: 45)
        state.preferences?.planPaused = false
        for day in list(state) {
            let plan = TrainingEngine.plan(state: state, at: day.date)
            #expect(day.name == WorkoutKind.displayName(plan.title) && day.minutes == plan.minutes)
        }
    }

    @Test static func nothingWhilePausedHeldOrSample() {
        var state = runner()
        state.preferences?.planPaused = true
        #expect(list(state).isEmpty && UpcomingDays.stop(state, now: morning) == .paused)
        state = runner()
        state.isDemo = true
        #expect(list(state).isEmpty && UpcomingDays.stop(state, now: morning) == .sample)
        state = runner()
        state.checkIns = [WeeklyCheckIn(date: monday, energy: 4, recovery: "Okay", restingHR: 62,
                                        warningSymptoms: true, note: "", overall: 4)]
        #expect(list(state).isEmpty && UpcomingDays.stop(state, now: morning) == .safetyHold)
        #expect(UpcomingDays.stop(runner(), now: morning) == nil)
    }

    @Test static func todayEndsWhenItsWorkoutStarts() {
        var state = runner()
        state.activeSession = ActiveSession(startedAt: morning, kind: .walkRun, resumedAt: morning, goalMinutes: 30)
        #expect(offsets(list(state)).first == 2)
        state = runner()
        state.workouts = [WorkoutRecord(date: morning, title: "Walk & jog", seconds: 1800, effort: .moderate)]
        #expect(offsets(list(state)).first == 2)
        // Deleting it brings today back; yesterday's workout never mattered.
        state.workouts[0].date = date(2026, 11, 29, 8)
        #expect(offsets(list(state)).first == 0)
    }

    @Test static func checkDueReplacesOneSession() {
        // Due on a Tuesday: the Wednesday after it, once.
        var days = list(runner(), nextCheck: date(2026, 12, 8, 15))
        #expect(offsets(days.filter(\.checkDue)) == [9])
        // Due on a planned day, whatever the time.
        days = list(runner(), nextCheck: date(2026, 12, 9, 23))
        #expect(offsets(days.filter(\.checkDue)) == [9])
        let reminders = Reminder.all(for: days, minuteOfDay: 480, now: morning)
        #expect(reminders.count == days.count)
        #expect(reminders.filter { $0.text == "Your fitness check is due. It updates your cardio age." }.map(\.id)
            == ["elerun.session.2026-12-09"])
        // Its day has passed, or it's past the 4 weeks.
        for due in [date(2026, 11, 20), date(2027, 1, 14), nil] {
            #expect(list(runner(), nextCheck: due).filter(\.checkDue).isEmpty)
        }
    }

    // MARK: Reminders

    @Test static func textAndTime() throws {
        let reminder = try #require(Reminder.all(for: list(runner()), minuteOfDay: 480, now: morning).first)
        #expect(Reminder.title == "Today's session" && reminder.text == "Walk & jog · 30 min")
        #expect(reminder.id == "elerun.session.2026-11-30")
        #expect(reminder.time == DateComponents(year: 2026, month: 11, day: 30, hour: 8, minute: 0))
        // Today's time has passed: the next planned day is first.
        let later = Reminder.all(for: list(runner()), minuteOfDay: 480, now: date(2026, 11, 30, 9))
        #expect(later.first?.id == "elerun.session.2026-12-02")
    }

    @Test static func clockChanges() throws {
        var newYork = Calendar(identifier: .gregorian)
        newYork.timeZone = try #require(TimeZone(identifier: "America/New_York"))
        // Clocks go back on November 1, 2026 and forward on March 14, 2027.
        for (start, label) in [(date(2026, 10, 30, 12, in: newYork), "back"), (date(2027, 3, 12, 12, in: newYork), "forward")] {
            let days = UpcomingDays.list(runner(days: Array(1...7)), now: start, calendar: newYork)
            #expect(Set(days.map(\.date)).count == 28, "\(label)")
            #expect(days.allSatisfy { newYork.component(.hour, from: $0.date) == 0 })
            let reminders = Reminder.all(for: days, minuteOfDay: 480, now: start, calendar: newYork)
            #expect(reminders.count == 27) // today's 8:00 has passed
            #expect(reminders.map(\.time.hour) == Array(repeating: 8, count: 27))
            #expect(reminders.map(\.time.minute) == Array(repeating: 0, count: 27))
            #expect(Set(reminders.map(\.id)).count == 27)
        }
        // 2:30 doesn't exist on March 14: an hour that does, on the same day.
        let spring = date(2027, 3, 12, 12, in: newYork)
        let night = Reminder.all(for: UpcomingDays.list(runner(days: Array(1...7)), now: spring, calendar: newYork),
                                 minuteOfDay: 150, now: spring, calendar: newYork)
        let skipped = try #require(night.first { $0.id == "elerun.session.2027-03-14" })
        #expect(skipped.time.day == 14 && skipped.time.hour == 3)
        let others = night.filter { $0.id != skipped.id }
        #expect(others.map(\.time.hour) == Array(repeating: 2, count: others.count))
    }

    // MARK: Turning them on and off

    actor Center: ReminderCenter {
        var status: ReminderPermission
        let answer: Bool
        private(set) var asked = 0
        private(set) var sent: [[Reminder]] = []
        init(_ status: ReminderPermission, answer: Bool = true) { self.status = status; self.answer = answer }
        func permission() -> ReminderPermission { status }
        func ask() -> Bool { asked += 1; status = answer ? .allowed : .denied; return answer }
        func replace(with reminders: [Reminder], keepingShown days: Set<String>) { sent.append(reminders) }
        func set(_ status: ReminderPermission) { self.status = status }
    }
    static func withDefaults(_ body: @MainActor (UserDefaults) async throws -> Void) async throws {
        let name = "elerun.tests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        try await body(defaults)
    }

    @Test static func offUntilChosen() async throws {
        try await withDefaults { defaults in
            let center = Center(.undecided)
            let settings = ReminderSettings(defaults: defaults, center: center)
            #expect(!settings.isOn && settings.minuteOfDay == 480)
            // Opening the app never asks and never schedules.
            await settings.checkPermission()
            settings.rebuild(for: list(runner()), now: morning)
            await settings.settled()
            #expect(await center.asked == 0)
            #expect(await center.sent.isEmpty)
            await settings.turnOn()
            settings.setTime(18 * 60 + 30)
            settings.rebuild(for: list(runner()), now: morning)
            settings.rebuild(for: list(runner()), now: morning) // unchanged: nothing sent
            await settings.settled()
            #expect(await center.asked == 1)
            #expect(await center.sent.map(\.count) == [12])
            // Remembered on this phone.
            let again = ReminderSettings(defaults: defaults, center: center)
            #expect(again.isOn && again.minuteOfDay == 18 * 60 + 30)
            settings.turnOff()
            await settings.settled()
            #expect(!settings.isOn)
            #expect(await center.sent.last == [])
        }
    }

    @Test static func blockedTurnsBackOff() async throws {
        try await withDefaults { defaults in
            let center = Center(.undecided, answer: false)
            let settings = ReminderSettings(defaults: defaults, center: center)
            await settings.turnOn()
            #expect(!settings.isOn && settings.isBlocked)
            // Asking again can't help, so it doesn't; allowing them in Settings does.
            await settings.turnOn()
            #expect(await center.asked == 1)
            #expect(!settings.isOn && settings.isBlocked)
            await center.set(.allowed)
            await settings.checkPermission()
            #expect(settings.isOn && !settings.isBlocked)
            // Turned off later in Settings.
            await center.set(.denied)
            await settings.checkPermission()
            #expect(!settings.isOn && settings.isBlocked)
        }
    }

    @Test static func eraseTurnsThemOff() async throws {
        try await withDefaults { defaults in
            let center = Center(.allowed)
            let settings = ReminderSettings(defaults: defaults, center: center)
            await settings.turnOn()
            settings.setTime(600)
            settings.rebuild(for: list(runner()), now: morning)
            settings.reset()
            await settings.settled()
            #expect(!settings.isOn && settings.minuteOfDay == 480)
            #expect(await center.sent.last == [])
            #expect(!ReminderSettings(defaults: defaults, center: center).isOn)
        }
    }
}
