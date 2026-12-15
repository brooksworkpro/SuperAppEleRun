import Foundation
import Observation
import UserNotifications

/// One notification on a planned run day. Never more than the session's name and minutes, or
/// that a check is due: no cardio age, heart rate or other health details.
struct Reminder: Equatable, Sendable {
    static let title = "Today's session"
    static let checkText = "Your fitness check is due. It updates your cardio age."
    var id: String
    /// Local year, month, day, hour and minute, so a clock change or travel keeps the time.
    var time: DateComponents
    var text: String

    static func all(for days: [UpcomingDay], minuteOfDay: Int, now: Date = .now, calendar: Calendar = .current) -> [Reminder] {
        days.compactMap { day in
            var wanted = calendar.dateComponents([.year, .month, .day], from: day.date)
            wanted.hour = minuteOfDay / 60
            wanted.minute = minuteOfDay % 60
            // Times skipped when clocks go forward become the next one that exists.
            guard let date = calendar.date(from: wanted), date > now else { return nil }
            return Reminder(id: id(day.date, calendar: calendar),
                            time: calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date),
                            text: day.checkDue ? checkText : "\(day.name) · \(day.minutes) min")
        }
    }

    static let idPrefix = "elerun.session."
    static func id(_ day: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: day)
        return idPrefix + [parts.year, parts.month, parts.day].map { String(format: "%02d", $0 ?? 0) }.joined(separator: "-")
    }
}

/// What reminders need from iOS, so tests can stand in for it.
protocol ReminderCenter: Sendable {
    func permission() async -> ReminderPermission
    func ask() async -> Bool
    /// Schedules exactly these. Reminders already shown stay only for the days listed.
    func replace(with reminders: [Reminder], keepingShown days: Set<String>) async
}
enum ReminderPermission: Sendable { case undecided, denied, allowed }

struct SystemReminderCenter: ReminderCenter {
    func permission() async -> ReminderPermission {
        await withCheckedContinuation { continuation in
            UNUserNotificationCenter.current().getNotificationSettings { settings in
                let permission: ReminderPermission = switch settings.authorizationStatus {
                case .notDetermined: .undecided
                case .denied: .denied
                default: .allowed
                }
                continuation.resume(returning: permission)
            }
        }
    }
    func ask() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert])) ?? false
    }
    func replace(with reminders: [Reminder], keepingShown days: Set<String>) async {
        let wanted = Set(reminders.map(\.id))
        let pending = await withCheckedContinuation { continuation in
            UNUserNotificationCenter.current().getPendingNotificationRequests { continuation.resume(returning: $0.map(\.identifier)) }
        }
        let shown = await withCheckedContinuation { continuation in
            UNUserNotificationCenter.current().getDeliveredNotifications { continuation.resume(returning: $0.map(\.request.identifier)) }
        }
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: pending.filter { $0.hasPrefix(Reminder.idPrefix) && !wanted.contains($0) })
        center.removeDeliveredNotifications(withIdentifiers: shown.filter { $0.hasPrefix(Reminder.idPrefix) && !days.contains($0) })
        for reminder in reminders {
            let content = UNMutableNotificationContent()
            content.title = Reminder.title
            content.body = reminder.text
            let trigger = UNCalendarNotificationTrigger(dateMatching: reminder.time, repeats: false)
            // The same ID replaces the one already waiting.
            center.add(UNNotificationRequest(identifier: reminder.id, content: content, trigger: trigger)) { error in
                if let error { NSLog("EleRun reminder not scheduled: \(error.localizedDescription)") }
            }
        }
    }
}

/// Reminders the person chose to turn on. Kept on this phone in UserDefaults like
/// DataExportRecord, never in the saved data or a backup file.
@MainActor @Observable
final class ReminderSettings {
    private enum Key {
        static let on = "elerun.remindersOn-v1"
        static let minute = "elerun.reminderMinute-v1"
    }
    /// 8:00 AM.
    static let defaultMinute = 8 * 60
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let center: any ReminderCenter
    private(set) var isOn: Bool
    private(set) var minuteOfDay: Int
    /// iOS said no: the toggle is off and Settings is the only way to allow them.
    private(set) var isBlocked = false
    @ObservationIgnored private var scheduled: (reminders: [Reminder], shown: Set<String>)?
    @ObservationIgnored private var work: Task<Void, Never>?

    init(defaults: UserDefaults = .standard, center: any ReminderCenter = SystemReminderCenter()) {
        self.defaults = defaults
        self.center = center
        isOn = defaults.bool(forKey: Key.on)
        let saved = defaults.object(forKey: Key.minute) as? Int
        minuteOfDay = saved.flatMap { (0..<1440).contains($0) ? $0 : nil } ?? Self.defaultMinute
    }

    /// Asks iOS for permission the first time, and only here.
    func turnOn() async {
        let allowed = switch await center.permission() {
        case .allowed: true
        case .undecided: await center.ask()
        case .denied: false
        }
        isBlocked = !allowed
        set(on: allowed)
    }
    func turnOff() {
        set(on: false)
        cancelAll()
    }
    func setTime(_ minute: Int) {
        guard (0..<1440).contains(minute) else { return }
        minuteOfDay = minute
        defaults.set(minute, forKey: Key.minute)
    }

    /// On return to the app: follow a change made in iOS Settings, without ever asking.
    func checkPermission() async {
        guard isOn || isBlocked else { return }
        switch await center.permission() {
        case .allowed where isBlocked: // They asked for reminders, then allowed them in Settings.
            isBlocked = false
            set(on: true)
        case .denied where isOn:
            isBlocked = true
            turnOff()
        case .undecided: // A new phone restored from a backup hasn't been asked.
            isBlocked = false
            turnOff()
        default: break
        }
    }

    /// Replaces every scheduled reminder. Skips the work when nothing changed.
    func rebuild(for days: [UpcomingDay], now: Date = .now) {
        guard isOn else { return }
        let reminders = Reminder.all(for: days, minuteOfDay: minuteOfDay, now: now)
        let shown = Set(days.map { Reminder.id($0.date) })
        guard scheduled?.reminders != reminders || scheduled?.shown != shown else { return }
        schedule(reminders, keepingShown: shown)
    }

    /// After Erase all data: off, with nothing left waiting.
    func reset() {
        isBlocked = false
        isOn = false
        minuteOfDay = Self.defaultMinute
        [Key.on, Key.minute].forEach(defaults.removeObject(forKey:))
        cancelAll()
    }

    /// Lets tests wait for iOS to be told.
    func settled() async { await work?.value }

    private func set(on: Bool) {
        isOn = on
        scheduled = nil
        defaults.set(on, forKey: Key.on)
    }
    private func cancelAll() { schedule([], keepingShown: []) }
    private func schedule(_ reminders: [Reminder], keepingShown shown: Set<String>) {
        scheduled = (reminders, shown)
        // One at a time, in order, so the newest list is always the last one sent.
        work = Task { [center, previous = work] in
            await previous?.value
            await center.replace(with: reminders, keepingShown: shown)
        }
    }
}
