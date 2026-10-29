import SwiftUI

/// Settings → Notifications: the three reminders, each with a switch and a time.
struct NotificationsView: View {
    @Environment(TodayStore.self) private var today
    @State private var errorMessage: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.section) {
                if let errorMessage { ErrorNote(message: errorMessage) }
                Text("Reminders come from your phone, not a server, and stop on days they have nothing to say.")
                    .font(.nfBody)
                    .foregroundStyle(.inkMuted)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(spacing: 0) {
                    ForEach(Reminder.allCases) { reminder in
                        ReminderRow(reminder: reminder, onChange: replan, onDenied: { errorMessage = $0 })
                        if reminder != Reminder.allCases.last { RowDivider() }
                    }
                }
                .padding(.horizontal, 16)
                .background(.surface, in: .rect(cornerRadius: Radius.panel))
                .overlay(RoundedRectangle(cornerRadius: Radius.panel).strokeBorder(.border))
            }
            .screenPadding()
        }
        .background(.canvas)
        .navigationTitle("Notifications")
        .navigationBarTitleDisplayMode(.inline)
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
                        .font(.nfHeadline)
                        .foregroundStyle(.ink)
                    Text(reminder.detail)
                        .font(.nfCaption)
                        .foregroundStyle(.inkMuted)
                }
            }
            .tint(Flow.recover.solid)
            .accessibilityIdentifier("reminder-\(reminder.rawValue)")
            if isOn {
                DatePicker(reminder == .weekly ? "Sundays at" : "At", selection: time, displayedComponents: .hourAndMinute)
                    .font(.nfLabel)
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
