import SwiftUI

/// The reminder toggle, its time and what to do when iOS blocks it. Shared by You › Training
/// and the last first-run step.
struct ReminderRows: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var typeSize
    private var reminders: ReminderSettings { store.reminders }
    private var time: Binding<Date> {
        Binding(get: {
            Calendar.current.date(bySettingHour: reminders.minuteOfDay / 60, minute: reminders.minuteOfDay % 60,
                                  second: 0, of: .now) ?? .now
        }, set: { date in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
            reminders.setTime((parts.hour ?? 8) * 60 + (parts.minute ?? 0))
            store.refreshUpcoming()
        })
    }

    var body: some View {
        Toggle(isOn: Binding(get: { reminders.isOn }, set: { turnOn in
            guard turnOn else { return reminders.turnOff() }
            Task { await reminders.turnOn(); store.refreshUpcoming() }
        })) { YouRow(title: "Reminders", subtitle: "On planned days", icon: "bell", chevron: false) }
            .accessibilityIdentifier("reminders.toggle")
        if reminders.isOn {
            line
            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: 12))
            layout {
                YouRow(title: "Reminder time", icon: "clock", chevron: false).accessibilityHidden(true)
                DatePicker("Reminder time", selection: time, displayedComponents: .hourAndMinute)
                    .labelsHidden().datePickerStyle(.compact).frame(minHeight: 44)
                    .accessibilityIdentifier("reminders.time")
            }
        } else if reminders.isBlocked {
            line
            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 12))
            layout {
                Text("Notifications are off for EleRun.").font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button {
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                } label: { Text("Open settings").minimumTapTarget() }
                    .font(RunType.footnote).foregroundStyle(RunStyle.accentText).buttonStyle(.plain)
                    .accessibilityIdentifier("reminders.openSettings")
            }.frame(minHeight: 52)
        }
    }
    private var line: some View { Rectangle().fill(RunStyle.border).frame(height: 1).accessibilityHidden(true) }
}
