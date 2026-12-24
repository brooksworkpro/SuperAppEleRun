import SwiftUI
import WidgetKit

/// Writes the Home Screen widget's one small file (see `WidgetSnapshot`) with the journal's
/// file protection, and reloads the widget only when what's in the file changes.
@MainActor
final class WidgetFile {
    private let url: URL?
    private let reload: @Sendable () -> Void
    private let queue = DispatchQueue(label: "app.elerun.widget", qos: .utility)
    private var written: WidgetSnapshot??

    init(url: URL? = WidgetSnapshot.fileURL,
         reload: @escaping @Sendable () -> Void = { WidgetCenter.shared.reloadTimelines(ofKind: WidgetSnapshot.kind) }) {
        self.url = url
        self.reload = reload
    }

    /// Nil deletes the file: sample data, Erase and an ended subscription leave the widget
    /// asking to open EleRun.
    func update(_ snapshot: WidgetSnapshot?) {
        guard let url, written != .some(snapshot) else { return }
        written = .some(snapshot)
        queue.async { [reload] in
            do {
                if try Self.save(snapshot, to: url) { reload() }
            } catch {
                NSLog("EleRun widget file not updated: \(error.localizedDescription)")
                Task { @MainActor in self.written = nil }
            }
        }
    }

    /// Lets tests wait for the file.
    func settled() async {
        await withCheckedContinuation { continuation in queue.async { continuation.resume() } }
    }

    /// True when the file changed.
    private nonisolated static func save(_ snapshot: WidgetSnapshot?, to url: URL) throws -> Bool {
        let current = try? Data(contentsOf: url)
        guard let snapshot else {
            guard FileManager.default.fileExists(atPath: url.path) else { return false }
            try FileManager.default.removeItem(at: url)
            return true
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys // the same content is always the same bytes
        let data = try encoder.encode(snapshot)
        guard data != current else { return false }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        return true
    }
}

extension WidgetSnapshot {
    /// Nil on sample data, or once the subscription is over. `upcoming` is the list reminders
    /// use (`UpcomingDays`); `end` is when a subscription that won't renew ends.
    init?(state: SavedState, upcoming: [UpcomingDay], cardioAge: Double?, isEstimate: Bool, nextCheck: Date?,
          colors: Colors = .ember, before end: Date? = nil, now: Date = .now, calendar: Calendar = .current) {
        guard !state.isDemo, end.map({ now < $0 }) ?? true else { return nil }
        func key(_ date: Date) -> String { Self.key(date, timeZone: calendar.timeZone) }
        let today = calendar.startOfDay(for: now)
        firstDay = key(today)
        let last = calendar.date(byAdding: .day, value: UpcomingDays.length - 1, to: today) ?? today
        lastDay = key(end.map { min($0, last) } ?? last)
        days = upcoming.map { Day(day: key($0.date), name: $0.name, minutes: $0.minutes) }
        stop = switch UpcomingDays.stop(state, now: now) {
        case .safetyHold: .safetyHold
        case .paused: .paused
        case .sample, nil: nil
        }
        self.today = state.activeSession != nil ? .underway
            : state.workouts.contains { calendar.isDate($0.date, inSameDayAs: now) } ? .done : nil
        self.cardioAge = cardioAge.map(FitnessScience.ageLabel)
        self.isEstimate = isEstimate
        self.nextCheck = nextCheck.map(key)
        self.colors = colors
    }
}

extension BrandPalette {
    /// The colorway's colors for the widget, which can't see the app's theme.
    static func widgetColors(_ name: String) -> WidgetSnapshot.Colors {
        let palette = BrandPalette()
        palette.name = name
        func hex(_ color: Color) -> UInt32 {
            var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0
            UIColor(color).getRed(&red, green: &green, blue: &blue, alpha: nil)
            func channel(_ value: CGFloat) -> UInt32 { UInt32((min(1, max(0, value)) * 255).rounded()) }
            return channel(red) << 16 | channel(green) << 8 | channel(blue)
        }
        return .init(accent: palette.hex, accentText: hex(palette.readableAccent),
                     goal: hex(palette.goal), secondaryText: hex(palette.secondaryText))
    }
}

extension EleRunStore {
    /// The chosen colorway, or Ember when it isn't unlocked.
    var ownedColorway: String {
        let name = preferences.appTheme
        guard let colorway = AppColorway.all.first(where: { $0.name == name }), runnerVault.owns(colorway) else { return "Ember" }
        return name
    }
    func widgetSnapshot(_ upcoming: [UpcomingDay], before end: Date?) -> WidgetSnapshot? {
        WidgetSnapshot(state: state, upcoming: upcoming, cardioAge: cardioAge, isEstimate: isProfileEstimate,
                       nextCheck: nextCheck, colors: BrandPalette.widgetColors(ownedColorway), before: end)
    }
}
