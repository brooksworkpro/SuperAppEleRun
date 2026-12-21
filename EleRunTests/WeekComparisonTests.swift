import Foundation
import Testing
@testable import EleRun

@Suite enum WeekComparisonTests {
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        calendar.firstWeekday = 1
        return calendar
    }

    static func day(_ day: Int, hour: Int = 12, month: Int = 3) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour))!
    }

    static func run(_ date: Date, time: Double = 1200, km: Double? = 3) -> WorkoutRecord {
        WorkoutRecord(date: date, title: "Workout", seconds: time, distanceKM: km, effort: .vigorous)
    }

    static func compare(_ workouts: [WorkoutRecord], _ metric: WeekComparison.Metric = .time,
                        anchor: Date = day(11), now: Date = day(11)) -> WeekComparison {
        WeekComparison(workouts: workouts, weekOf: anchor, now: now, metric: metric, calendar: calendar)
    }

    @Test static func comparesTheSameWeekdayAndClockAcrossSpringForward() {
        let chart = compare([run(day(4)), run(day(4, hour: 13)), run(day(11)), run(day(11, hour: 13)),
                             run(day(5)), run(day(12)), run(day(8))])
        #expect(chart.current.count == 3)
        #expect(chart.labels.first == day(9, hour: 0))
        #expect(chart.labels.last == day(15, hour: 0))
        #expect(chart.previous.last?.date == day(4, hour: 0))
        #expect(chart.previous.last?.cumulative.value == 1200)
        #expect(chart.current.last?.cumulative.value == 1200)
        #expect(chart.through == day(11))
        #expect(chart.current.first?.cumulative.amount == nil)
    }

    @Test static func includesCompleteEarlierWeeksAcrossAutumnClockChange() {
        let records = [run(day(25, hour: 23, month: 10)), run(day(26, hour: 0, month: 10)),
                       run(day(1, hour: 23, month: 11)), run(day(2, hour: 0, month: 11))]
        let chart = compare(records, anchor: day(1, month: 11), now: day(2, month: 11))
        #expect(chart.current.count == 7 && chart.previous.count == 7)
        #expect(chart.current.last?.cumulative.count == 2)
        #expect(chart.previous.last?.cumulative.count == 1)
        #expect(chart.current.first?.date == day(26, hour: 0, month: 10))
        #expect(chart.through == nil)
    }

    @Test static func dailyRowsAreNewestFirstAndRunningTimeIsUnweighted() {
        let first = run(day(9, hour: 6), time: 1200)
        let second = run(day(9, hour: 18), time: 600)
        let chart = compare([first, run(day(11), time: 90), second, run(day(2))])
        #expect(chart.current[0].workouts.map(\.id) == [second.id, first.id])
        #expect(chart.current.map(\.cumulative.value) == [1800, 1800, 1890])
        #expect(chart.current[1].workouts.isEmpty)
        #expect(chart.comparison(at: 1, units: .metric).contains("more"))
        #expect(first.heartMinutes == 40)
    }

    @Test static func includesEditsWithoutInventingClearedDistances() {
        var cleared = run(day(10), km: nil)
        cleared.capture = WorkoutCapture(mode: .outdoor, distanceMeters: 5000)
        cleared.distanceWasEdited = true
        var edited = run(day(9), km: 1.5)
        edited.capture = WorkoutCapture(mode: .outdoor, distanceMeters: 2200)
        edited.distanceWasEdited = true
        let chart = compare([edited, cleared, run(day(3))], .distance)
        let total = chart.current[2].cumulative
        #expect(total.amount == 1.5 && total.measured == 1 && total.count == 2)
        #expect(!total.isComplete)
        #expect(!chart.comparison(at: 2, units: .imperial).contains("less"))
        #expect(chart.metric.format(1.609344, units: .imperial).contains("mi"))
        #expect(chart.metric.format(1.609344, units: .metric).contains("km"))
    }

    @Test static func elevationRequiresCoverageAndSeparatesFlatFromUnknown() {
        var hill = run(day(9), km: 1)
        hill.capture = WorkoutCapture(mode: .outdoor, distanceMeters: 1000,
            elevationTotals: RecordedElevation(ascentMeters: 23, observedDistanceMeters: 800))
        var flat = run(day(3), km: 1)
        flat.capture = WorkoutCapture(mode: .outdoor, distanceMeters: 1000,
            elevationTotals: RecordedElevation(ascentMeters: 0, observedDistanceMeters: 950))
        let chart = compare([hill, flat], .ascent)
        #expect(chart.current.last?.cumulative.amount == 23)
        #expect(chart.previous.last?.cumulative.amount == 0)
        #expect(chart.comparison(at: 2, units: .metric).contains("23 m"))
        hill.capture?.elevationTotals?.observedDistanceMeters = 799
        #expect(WeekComparison.Metric.ascent.amount(in: hill) == nil)
        hill.capture?.elevationTotals?.observedDistanceMeters = 900
        hill.capture?.gaps = 1
        #expect(WeekComparison.Metric.ascent.amount(in: hill) == nil)
        hill.capture?.gaps = 0
        hill.distanceKM = 2
        #expect(WeekComparison.Metric.ascent.amount(in: hill) == nil)
        flat.capture?.mode = .indoor
        #expect(WeekComparison.Metric.ascent.amount(in: flat) == nil)
    }

    @Test static func scrubCannotSelectTheFutureOrAnInvalidDay() {
        let chart = compare([], anchor: day(18))
        #expect(chart.dayIndex(at: -2) == 0)
        #expect(chart.dayIndex(at: 0.2) == 1)
        #expect(chart.dayIndex(at: 1) == 2)
        #expect(chart.dayIndex(at: .nan) == 2)
        let monday = compare([], anchor: day(9), now: day(9, hour: 0))
        #expect(monday.dayIndex(at: 1) == 0)
        #expect(monday.current.count == 1)
        #expect(monday.comparison(at: 0, units: .metric).contains("No workouts"))
    }

    @Test static func invalidDurationsDoNotCountAsWorkoutsOrDistance() {
        let chart = compare([0.0, -2.0, .infinity, .nan, 90000].map { run(day(9), time: $0) }, .distance)
        #expect(chart.current.last?.cumulative.amount == nil)
        #expect(chart.current.last?.cumulative.count == 0)
    }
}
