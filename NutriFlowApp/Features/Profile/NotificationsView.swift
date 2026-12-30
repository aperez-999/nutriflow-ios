import SwiftUI
import UIKit
import UserNotifications

/// Settings → Notifications: the three reminders, each with a switch and a time.
struct NotificationsView: View {
    @Environment(TodayStore.self) private var today
    @State private var errorMessage: String?
    /// Notifications are off for NutriFlow in iOS Settings, so no reminder can show.
    @State private var blocked = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.section) {
                if blocked {
                    VStack(alignment: .leading, spacing: 8) {
                        ErrorNote(message: "Notifications are off for NutriFlow, so reminders can’t show.")
                        if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                            Link("Turn them on in Settings", destination: url)
                                .nfFont(.label)
                                .foregroundStyle(.tint)
                                .frame(minHeight: 44)
                                .accessibilityIdentifier("openNotificationSettings")
                        }
                    }
                } else if let errorMessage {
                    ErrorNote(message: errorMessage)
                }
                Text("Only when there’s something to do.")
                    .nfFont(.body)
                    .foregroundStyle(.inkMuted)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(spacing: 0) {
                    ForEach(Reminder.allCases) { reminder in
                        ReminderRow(reminder: reminder, onChange: replan, onDenied: { errorMessage = $0 })
                        if reminder != Reminder.allCases.last { RowDivider() }
                    }
                }
                .rowGroup()
            }
            .screenPadding()
        }
        .themedBackground()
        .navigationTitle("Notifications")
        // Checked on opening and on coming back from Settings.
        .task(id: errorMessage) { await checkPermission() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            Task { await checkPermission() }
        }
        .navigationBarTitleDisplayMode(.inline)
    }

    private func checkPermission() async {
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        blocked = status == .denied
    }

    private func replan() {
        Task { await today.planReminders() }
    }
}

private struct ReminderRow: View {
    let reminder: Reminder
    let onChange: () -> Void
    let onDenied: (String?) -> Void

    @AppStorage private var isOn: Bool
    @AppStorage private var minutes: Int

    init(reminder: Reminder, onChange: @escaping () -> Void, onDenied: @escaping (String?) -> Void) {
        self.reminder = reminder
        self.onChange = onChange
        self.onDenied = onDenied
        _isOn = AppStorage(wrappedValue: false, reminder.enabledKey)
        _minutes = AppStorage(wrappedValue: reminder.defaultMinutes, reminder.minutesKey)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(isOn: Binding(get: { isOn }, set: set)) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(reminder.title)
                        .nfFont(.headline)
                        .foregroundStyle(.ink)
                    Text(reminder.detail)
                        .nfFont(.caption)
                        .foregroundStyle(.inkMuted)
                }
            }
            .tint(Flow.recover.solid)
            .accessibilityIdentifier("reminder-\(reminder.rawValue)")
            if isOn {
                DatePicker(reminder == .weekly ? "Sundays at" : "At", selection: time, displayedComponents: .hourAndMinute)
                    .nfFont(.label)
                    .tint(.ink)
                    .transition(.nfArrive)
            }
        }
        .padding(.vertical, 12)
        .animation(.nfBase, value: isOn)
    }

    private var time: Binding<Date> {
        Binding {
            Calendar.current.date(from: DateComponents(hour: minutes / 60, minute: minutes % 60)) ?? .now
        } set: { date in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
            minutes = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
            onChange()
        }
    }

    private func set(_ on: Bool) {
        onDenied(nil)
        guard on else {
            isOn = false
            onChange()
            return
        }
        Task {
            if await Reminders.requestPermission() {
                isOn = true
                onChange()
            } else {
                onDenied("Notifications are off for NutriFlow. Turn them on in the Settings app to get reminders.")
            }
        }
    }
}
