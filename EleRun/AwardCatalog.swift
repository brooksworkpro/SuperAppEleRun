import SwiftUI

struct RunBadge: Identifiable {
    let id: String
    let title: String
    let symbol: String
    let shape: String
    let color: Color
    let earned: Bool
    let requirement: String
    var category = "Consistency"
    var number: String? = nil
    var earnedAt: Date? = nil
    var progressCaption = ""

    var caption: String {
        guard earned, let earnedAt else { return progressCaption }
        let sameYear = Calendar.current.isDate(earnedAt, equalTo: .now, toGranularity: .year)
        return sameYear ? earnedAt.formatted(.dateTime.month(.abbreviated).day()) : earnedAt.formatted(.dateTime.month(.abbreviated).day().year())
    }
    var detailCaption: String {
        guard earned, let earnedAt else { return progressCaption }
        return "Earned " + earnedAt.formatted(.dateTime.month(.abbreviated).day().year())
    }

    @MainActor static func badges(store: EleRunStore) -> [RunBadge] {
        badges(workouts: store.workouts, checkIns: store.state.checkIns, fitnessResults: store.fitnessResults,
               units: store.preferences.units)
    }

    /// Every medal, from the saved history alone.
    @MainActor static func badges(workouts runs: [WorkoutRecord], checkIns: [WeeklyCheckIn], fitnessResults: [FitnessResult],
                                  units: RunUnits, calendar: Calendar = .current) -> [RunBadge] {
        let earnedLevel = RewardJourney.level(RewardJourney.xp(workouts: runs, checkIns: checkIns, calendar: calendar))
        let facts = AwardFacts(workouts: runs, checkIns: checkIns, fitnessResults: fitnessResults, units: units,
                               level: earnedLevel, calendar: calendar)
        let totalKM = runs.compactMap(\.completedDistanceKM).reduce(0, +)
        var badges: [RunBadge] = []
        let shapes = ["circle.fill", "hexagon.fill", "shield.fill", "star.fill", "seal.fill", "diamond.fill", "app.fill"]
        let colors = [RunStyle.orange, RunStyle.blue, RunStyle.green, RunStyle.purple, Color.pink, Color.yellow]
        func add(_ id: String, _ title: String, _ symbol: String, _ requirement: String, _ earned: Bool,
                 _ category: String = "Consistency", _ number: String? = nil) {
            let index = badges.count
            badges.append(RunBadge(id: id, title: title, symbol: symbol, shape: shapes[index % shapes.count],
                color: colors[index % colors.count], earned: earned, requirement: requirement, category: category, number: number))
        }
        add("first", "Day One", "shoeprints.fill", "Save your first workout.", !runs.isEmpty)
        add("check", "Checked In", "checklist", "Complete your first weekly check-in.", !checkIns.isEmpty)
        add("measured", "Fitness Result", "gauge.with.dots.needle.67percent", "Save a lab, test, or wearable VO₂max result. Profile estimates don’t count.", !fitnessResults.isEmpty, "Heart")
        let longest = runs.compactMap(\.distanceKM).max() ?? 0
        // IDs and physical thresholds remain identical in both display systems.
        for (km, title, label) in [(1.609344, "First Mile", "1"), (5.0, "First 5K", "5K"), (8.04672, "Five Miler", "5mi"),
                                  (10.0, "First 10K", "10K"), (16.09344, "Ten Miler", "10"), (21.0975, "Half Marathon", "½"), (42.195, "Marathoner", "42K")] {
            let distance = units.milestoneDistance(km)
            let name = km >= 21 ? title : "First \(distance)"
            add("single-\(label)", name, "road.lanes", "Log at least \(distance) in one workout.", longest >= km, "Distance", distance)
        }
        for miles in [5, 10, 25, 50, 100, 150, 200, 250, 300, 400, 500] {
            let distance = units.milestoneDistance(Double(miles) * 1.609344)
            add("miles-\(miles)", "\(distance) Total", "shoeprints.fill", "Accumulate \(distance) across saved workouts, at your own pace.", totalKM / 1.609344 >= Double(miles), "Distance", distance)
        }
        for count in [5, 10, 25, 50, 100, 200] {
            add("runs-\(count)", "\(count) Runs", "figure.run", "Save \(count) workouts. There is no deadline and no speed bonus.", runs.count >= count, "Consistency", "\(count)")
        }
        for count in [4, 12, 26, 52] {
            add("checks-\(count)", "\(count) Check-ins", "checklist", "Complete a check-in in \(count) different calendar weeks.", checkIns.count >= count, "Consistency", "\(count)")
        }
        let minutes = runs.reduce(0) { $0 + $1.seconds / 60 }
        for hours in [10, 24, 50, 100] {
            add("hours-\(hours)", "\(hours) Hours Moving", "clock.fill", "Accumulate \(hours) hours of saved activity. Rest when you need to.", minutes >= Double(hours * 60), "Consistency", "\(hours)h")
        }
        let heartMinutes = runs.reduce(0) { $0 + $1.heartMinutes }
        for total in [100, 500, 1000, 2500, 5000, 10000] {
            add("heart-\(total)", "\(total.formatted()) Activity Minutes", "heart.fill", "Log \(total.formatted()) activity minutes. Moderate counts once; vigorous twice.", heartMinutes >= Double(total), "Heart", total >= 1000 ? "\(total / 1000)K" : "\(total)")
        }
        add("week", "Active Week", "heart.fill", "Log 150 activity minutes in a calendar week. Moderate counts once; vigorous twice.", facts.bestWeek >= 150, "Heart", "150")
        for level in [3, 5, 10, 12, 15, 20, 25, 30] {
            add("level-\(level)", level == 3 ? "Warming Up" : "Level \(level)", "chevron.up", "Reach level \(level) through saved workouts and check-ins.", earnedLevel >= level, "Consistency", "\(level)")
        }
        add("weekend", "Weekend Warrior", "sun.max.fill", "Save an activity on Saturday or Sunday.", runs.contains { calendar.isDateInWeekend($0.date) })
        add("morning", "Early Riser", "sunrise.fill", "Save a workout starting from 5 am to before 9 am.", runs.contains { (5..<9).contains(calendar.component(.hour, from: $0.date)) })
        add("evening", "After Dark", "moon.stars.fill", "Save a workout starting at 8 pm or later. Stay visible and choose a safe place.", runs.contains { calendar.component(.hour, from: $0.date) >= 20 })
        for (months, title) in [([12, 1, 2], "Winter Runner"), ([3, 4, 5], "Spring Runner"), ([6, 7, 8], "Summer Runner"), ([9, 10, 11], "Fall Runner")] {
            add(title, title, title == "Winter Runner" ? "snowflake" : "leaf.fill", "Log activity in \(title.lowercased().replacingOccurrences(of: " runner", with: "")). Calendar seasons use Northern Hemisphere months.", runs.contains { months.contains(calendar.component(.month, from: $0.date)) }, "Holidays")
        }
        for (month, day, title, symbol) in calendarAwards {
            add("date-\(month)-\(day)", title, symbol, "Save a workout on \(month)/\(day). Any year, using your local calendar.", runs.contains { calendar.component(.month, from: $0.date) == month && calendar.component(.day, from: $0.date) == day }, "Holidays")
        }
        let ordered = runs.sorted { $0.date < $1.date }
        let gaps = zip(ordered, ordered.dropFirst()).map { pair in calendar.dateComponents([.day], from: pair.0.date, to: pair.1.date).day ?? 0 }
        add("back", "Back at It", "arrow.uturn.up", "Save a workout after a gap of at least 7 days.", gaps.contains { $0 >= 7 }, "Comebacks")
        add("comeback", "The Comeback", "arrow.counterclockwise", "Save a workout after a gap of at least 30 days.", gaps.contains { $0 >= 30 }, "Comebacks")
        return badges.sorted { $0.earned && !$1.earned }.map { facts.applying(to: $0) }
    }

    private static let calendarAwards: [(Int, Int, String, String)] = [
        (1, 1, "New Year, Same You", "sparkles"), (2, 14, "Be Mine", "heart.fill"), (2, 29, "Leap Day", "hare.fill"),
        (3, 14, "Pi Day", "number"), (3, 17, "St. Patrick's Run", "leaf.fill"), (4, 22, "Earth Day", "globe.americas.fill"),
        (6, 21, "June Solstice", "sun.max.fill"), (7, 4, "Fourth of July", "star.fill"), (9, 18, "Air Force Birthday", "airplane"),
        (9, 29, "World Heart Day", "heart.fill"), (10, 31, "Halloween Run", "theatermasks.fill"),
        (11, 11, "Veterans Day", "star.fill"), (12, 25, "Christmas Run", "tree.fill"), (12, 31, "Last Run of the Year", "sparkles")
    ]
}
