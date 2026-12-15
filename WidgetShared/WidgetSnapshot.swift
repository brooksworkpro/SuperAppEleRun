import Foundation

/// Everything the Home Screen widget shows for the next 4 weeks, and nothing else: no
/// workouts, routes or heart rate. The app writes it as one small file in the shared App Group
/// folder (`WidgetFile`); the widget only reads it.
struct WidgetSnapshot: Codable, Equatable, Sendable {
    struct Day: Codable, Equatable, Sendable {
        var day: String
        var name: String
        var minutes: Int
    }
    enum Stop: String, Codable, Sendable { case safetyHold, paused }
    /// What already happened on `firstDay`, the day the file was written.
    enum Today: String, Codable, Sendable { case underway, done }
    /// The person's colorway, as the app draws it on dark.
    struct Colors: Codable, Equatable, Sendable {
        var accent: UInt32
        var accentText: UInt32
        var goal: UInt32
        var secondaryText: UInt32
        static let ember = Colors(accent: 0xFF6B2C, accentText: 0xFF8A57, goal: 0x2BD9C6, secondaryText: 0xA1A1A6)
    }

    /// Days are local dates like "2026-12-15", so each session stays on its day in any time zone.
    var firstDay: String
    var lastDay: String
    var days: [Day]
    var stop: Stop?
    var today: Today?
    /// As the app shows it ("51", "≤25"), or nil without one.
    var cardioAge: String?
    var isEstimate: Bool
    var nextCheck: String?
    var colors: Colors

    static let group = "group.app.rork.7j5j2p2uu7hr0fcg8wx53"
    static let kind = "EleRunToday"
    /// Nil only when the app was built without its App Group.
    static var fileURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?
            .appending(path: "Library/Application Support/EleRun/widget-v1.json")
    }

    static func key(_ date: Date, timeZone: TimeZone = .current) -> String {
        let parts = gregorian(timeZone).dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
    static func date(_ key: String, timeZone: TimeZone = .current) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return gregorian(timeZone).date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }
    private static func gregorian(_ timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }
}

/// What the widget says on one day, in the order Today decides it.
enum WidgetState: Equatable, Sendable {
    case session(name: String, minutes: Int)
    case rest(next: Date?)
    case done(next: Date?)
    case underway, paused, safetyHold
    /// No file yet, or its 4 weeks are over.
    case openApp

    /// A session opens the workout screen; everything else opens Today.
    var link: URL {
        switch self {
        case .session, .underway: URL(string: "elerun://workout")!
        default: URL(string: "elerun://today")!
        }
    }
}

enum WidgetCheck: Equatable, Sendable { case due, on(Date) }

extension WidgetSnapshot {
    func state(on date: Date, timeZone: TimeZone = .current) -> WidgetState {
        let today = Self.key(date, timeZone: timeZone)
        guard today >= firstDay, today <= lastDay else { return .openApp }
        if stop == .safetyHold { return .safetyHold }
        let begun = today == firstDay ? self.today : nil
        if begun == .underway { return .underway }
        let next = days.first { $0.day > today }.flatMap { Self.date($0.day, timeZone: timeZone) }
        if begun == .done { return .done(next: next) }
        if stop == .paused { return .paused }
        guard let session = days.first(where: { $0.day == today }) else { return .rest(next: next) }
        return .session(name: session.name, minutes: session.minutes)
    }

    /// The next fitness check. Never due during a safety hold.
    func check(on date: Date, timeZone: TimeZone = .current) -> WidgetCheck? {
        guard let nextCheck, stop != .safetyHold, let day = Self.date(nextCheck, timeZone: timeZone) else { return nil }
        return nextCheck <= Self.key(date, timeZone: timeZone) ? .due : .on(day)
    }

    /// Now and every midnight after it, up to the day after the last one, when the widget
    /// asks to open the app.
    func changes(from now: Date, calendar: Calendar = .current) -> [Date] {
        guard let last = Self.date(lastDay, timeZone: calendar.timeZone) else { return [now] }
        let today = calendar.startOfDay(for: now)
        let days = calendar.dateComponents([.day], from: today, to: last).day ?? 0
        guard days >= 0 else { return [now] }
        return [now] + (1...(days + 1)).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
    }
}
