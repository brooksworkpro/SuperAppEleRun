import SwiftUI
import WidgetKit

struct TodayEntry: TimelineEntry {
    var date: Date
    var snapshot: WidgetSnapshot?

    var state: WidgetState { snapshot?.state(on: date) ?? .openApp }
    var colors: WidgetSnapshot.Colors { snapshot?.colors ?? .ember }

    /// For the widget gallery when there's no plan yet: made-up numbers, no one's data.
    static func example(_ date: Date) -> TodayEntry {
        let today = WidgetSnapshot.key(date)
        return TodayEntry(date: date, snapshot: WidgetSnapshot(
            firstDay: today, lastDay: today, days: [.init(day: today, name: "Walk & jog", minutes: 30)],
            cardioAge: "45", isEstimate: false,
            nextCheck: WidgetSnapshot.key(date.addingTimeInterval(28 * 86_400)), colors: .ember))
    }
}

struct TodayProvider: TimelineProvider {
    func placeholder(in context: Context) -> TodayEntry { .example(.now) }

    func getSnapshot(in context: Context, completion: @escaping (TodayEntry) -> Void) {
        let saved = try? read()
        completion(saved == nil && context.isPreview ? .example(.now) : TodayEntry(date: .now, snapshot: saved))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TodayEntry>) -> Void) {
        let now = Date.now
        do {
            let snapshot = try read()
            let entries = (snapshot?.changes(from: now) ?? [now]).map { TodayEntry(date: $0, snapshot: snapshot) }
            // Every midnight is already here. Reading again tomorrow only catches a new time zone.
            completion(Timeline(entries: entries, policy: entries.count > 1 ? .after(entries[1].date) : .never))
        } catch {
            // Locked since a restart, so the file can't be opened yet.
            completion(Timeline(entries: [TodayEntry(date: now)], policy: .after(now.addingTimeInterval(15 * 60))))
        }
    }

    private func read() throws -> WidgetSnapshot? {
        guard let url = WidgetSnapshot.fileURL, FileManager.default.fileExists(atPath: url.path) else { return nil }
        let data = try Data(contentsOf: url)
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }
}

struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetSnapshot.kind, provider: TodayProvider()) { entry in
            TodayWidgetView(entry: entry)
                .containerBackground(for: .widget) { WidgetBackground(colors: entry.colors) }
                .widgetURL(entry.state.link)
        }
        .configurationDisplayName("Today's session")
        .description("What's planned today. The wide size adds your cardio age and next check.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

/// Dark in every appearance. iOS takes it away itself in the tinted and clear styles.
struct WidgetBackground: View {
    var colors: WidgetSnapshot.Colors
    var body: some View {
        ZStack {
            Color(widgetHex: 0x121214)
            LinearGradient(colors: [Color(widgetHex: colors.accent).opacity(0.13), .clear], startPoint: .top, endPoint: .center)
        }
    }
}

struct TodayWidgetView: View {
    @Environment(\.widgetFamily) private var family
    var entry: TodayEntry

    var body: some View {
        Group {
            if family == .systemMedium, entry.state != .openApp, let snapshot = entry.snapshot {
                HStack(alignment: .top, spacing: 16) {
                    DayColumn(state: entry.state, date: entry.date, colors: entry.colors)
                    Rectangle().fill(.white.opacity(0.12)).frame(width: 1).accessibilityHidden(true)
                    CardioColumn(snapshot: snapshot, date: entry.date)
                }
            } else {
                DayColumn(state: entry.state, date: entry.date, colors: entry.colors)
            }
        }
        .foregroundStyle(Color(widgetHex: 0xF5F5F7))
        .environment(\.colorScheme, .dark)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}

/// The state: a symbol and label on top, the answer at the bottom.
private struct DayColumn: View {
    var state: WidgetState
    var date: Date
    var colors: WidgetSnapshot.Colors

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(systemName: symbol).font(.title3.weight(.semibold))
                .foregroundStyle(Color(widgetHex: symbolColor)).widgetAccentable()
                .accessibilityHidden(true)
            Spacer(minLength: 4)
            if case .session(let name, let minutes) = state {
                label("Today")
                Text(name).font(.headline).lineLimit(1).minimumScaleFactor(0.7)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("\(minutes)").font(.system(.largeTitle, weight: .light)).monospacedDigit()
                    Text("min").font(.subheadline).foregroundStyle(secondary)
                }.lineLimit(1).minimumScaleFactor(0.7)
                    .accessibilityElement(children: .ignore).accessibilityLabel("\(minutes) minutes")
            } else {
                Text(title).font(.headline).lineLimit(2).minimumScaleFactor(0.7)
                Text(detail).font(.footnote).foregroundStyle(secondary).lineLimit(3).minimumScaleFactor(0.7)
                    .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
    private func label(_ text: String) -> some View {
        Text(text).font(.footnote.weight(.semibold)).foregroundStyle(Color(widgetHex: colors.accentText)).widgetAccentable()
    }
    private var secondary: Color { Color(widgetHex: colors.secondaryText) }
    private var symbolColor: UInt32 {
        switch state {
        case .session, .underway, .openApp: colors.accent
        case .done: colors.goal
        case .rest, .paused, .safetyHold: colors.secondaryText
        }
    }
    private var symbol: String {
        switch state {
        case .session, .underway, .openApp: "figure.run"
        case .rest: "leaf"
        case .done: "checkmark.circle.fill"
        case .paused: "pause.circle"
        case .safetyHold: "exclamationmark.shield"
        }
    }
    private func nextDay(_ day: Date) -> String { "Next: \(WidgetDay.name(day, from: date))" }
    private var title: String {
        switch state {
        case .session(let name, _): name
        case .rest: "Rest day"
        case .done: "Done today"
        case .underway: "Workout in progress"
        case .paused: "Plan paused"
        case .safetyHold: "Workouts on hold"
        case .openApp: "Open EleRun"
        }
    }
    private var detail: String {
        switch state {
        case .session: ""
        case .rest(let next): next.map(nextDay) ?? "No session today."
        case .done(let next): next.map(nextDay) ?? "No sessions planned."
        case .underway: "Tap to go back to it."
        case .paused: "No sessions until you resume."
        case .safetyHold: "Review your last check-in."
        case .openApp: "See today's session."
        }
    }
}

private struct CardioColumn: View {
    var snapshot: WidgetSnapshot
    var date: Date
    private var secondary: Color { Color(widgetHex: snapshot.colors.secondaryText) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Cardio age").font(.footnote.weight(.semibold)) // primary: it sits on the tint
            Spacer(minLength: 4)
            if let age = snapshot.cardioAge {
                Text(age).font(.system(size: 44, weight: .light)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.6).privacySensitive()
                if snapshot.isEstimate {
                    Text("Profile estimate").font(.footnote).lineLimit(1).minimumScaleFactor(0.7)
                }
            } else {
                Text("Complete your profile").font(.headline).lineLimit(2).minimumScaleFactor(0.7)
            }
            if let check {
                Text(check).font(.footnote).foregroundStyle(secondary).lineLimit(1).minimumScaleFactor(0.7).padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
    private var check: String? {
        switch snapshot.check(on: date) {
        case .due: "Check due"
        case .on(let day): "Next check \(day.formatted(.dateTime.month(.abbreviated).day()))"
        case nil: nil
        }
    }
}

private enum WidgetDay {
    /// "Tomorrow", a weekday within the week, else "Dec 28".
    static func name(_ day: Date, from date: Date, calendar: Calendar = .current) -> String {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: day).day ?? 0
        if days == 1 { return "Tomorrow" }
        return day.formatted(days < 7 ? .dateTime.weekday(.wide) : .dateTime.month(.abbreviated).day())
    }
}

private extension Color {
    init(widgetHex hex: UInt32) {
        self.init(.sRGB, red: Double((hex >> 16) & 255) / 255,
                  green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255, opacity: 1)
    }
}
