import SwiftUI

/// A month at a time, to jump to any day in Fuel without paging week by week. Days with food
/// logged have a dot; days past the planning window are dimmed.
struct MonthCalendarSheet: View {
    let selected: DayKey
    let today: DayKey
    let loggedDays: Set<DayKey>
    /// The last day that can be picked.
    let maxDay: DayKey
    let onSelect: (DayKey) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.themeAccent) private var accent
    @AppStorage(WeekStart.storageKey) private var weekStart = WeekStart.monday
    /// The first day of the month on screen.
    @State private var month: Date
    @State private var forward = true

    init(selected: DayKey, today: DayKey, loggedDays: Set<DayKey>, maxDay: DayKey, onSelect: @escaping (DayKey) -> Void) {
        self.selected = selected
        self.today = today
        self.loggedDays = loggedDays
        self.maxDay = maxDay
        self.onSelect = onSelect
        _month = State(initialValue: Self.firstOfMonth(selected.startDate()))
    }

    private static func firstOfMonth(_ date: Date) -> Date {
        Calendar.current.date(from: Calendar.current.dateComponents([.year, .month], from: date)) ?? date
    }

    private var calendar: Calendar { .current }

    /// The month's days, with blanks before the 1st so it lands under its weekday.
    private var cells: [DayKey?] {
        let first = DayKey(month)
        let lead = (0..<7).first { weekStart.start(of: first).adding(days: $0) == first } ?? 0
        let count = calendar.range(of: .day, in: .month, for: month)?.count ?? 30
        return Array(repeating: nil, count: lead) + (0..<count).map { first.adding(days: $0) }
    }

    private var canGoForward: Bool {
        guard let next = calendar.date(byAdding: .month, value: 1, to: month) else { return false }
        return DayKey(next) <= maxDay
    }

    private func loggedCount(_ cells: [DayKey?]) -> Int {
        cells.compactMap { $0 }.filter { loggedDays.contains($0) && $0 <= today }.count
    }

    var body: some View {
        let cells = cells
        VStack(alignment: .leading, spacing: Space.group) {
            HStack(spacing: 4) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(month.formatted(.dateTime.month(.wide).year()))
                        .nfFont(.title)
                        .foregroundStyle(.ink)
                        .contentTransition(.opacity)
                    Text(loggedCount(cells) == 1 ? "1 day logged" : "\(loggedCount(cells)) days logged")
                        .nfFont(.caption)
                        .foregroundStyle(.inkMuted)
                        .contentTransition(.numericText())
                }
                Spacer()
                if selected != today || DayKey(month) != DayKey(Self.firstOfMonth(today.startDate())) {
                    Button("Today") { pick(today) }
                        .nfFont(.label)
                        .foregroundStyle(.ink)
                        .underline()
                        .padding(.trailing, 8)
                        .transition(.opacity)
                        .accessibilityIdentifier("calendarToday")
                }
                StepButton(systemImage: "chevron.left", label: "Month before") { step(-1) }
                StepButton(systemImage: "chevron.right", label: "Month after", isEnabled: canGoForward) { step(1) }
            }

            HStack(spacing: 0) {
                ForEach(Array(weekStart.initials.enumerated()), id: \.offset) { _, initial in
                    Text(initial)
                        .nfFont(.caption)
                        .foregroundStyle(.inkMuted)
                        .frame(maxWidth: .infinity)
                }
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
                ForEach(Array(cells.enumerated()), id: \.offset) { _, day in
                    if let day { cell(day) } else { Color.clear.frame(height: 44) }
                }
            }
            .id(month)
            .transition(.asymmetric(insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity),
                                    removal: .opacity))

            Spacer(minLength: 0)
        }
        .padding(.horizontal, Space.page)
        .padding(.top, Space.section)
        .padding(.bottom, Space.group)
        .animation(.nfBase, value: month)
        .gesture(DragGesture(minimumDistance: 30).onEnded { drag in
            if drag.translation.width < -40, canGoForward { step(1) }
            if drag.translation.width > 40 { step(-1) }
        })
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(.themeCanvas)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("monthCalendar")
    }

    private func step(_ months: Int) {
        guard let next = calendar.date(byAdding: .month, value: months, to: month) else { return }
        forward = months > 0
        month = next
    }

    private func pick(_ day: DayKey) {
        onSelect(day)
        dismiss()
    }

    private func cell(_ day: DayKey) -> some View {
        let isSelected = day == selected
        let isToday = day == today
        let isAvailable = day <= maxDay
        let onSelected = Color.onAccent(accent)
        return Button { pick(day) } label: {
            VStack(spacing: 3) {
                Text(day.startDate().formatted(.dateTime.day()))
                    .nfFont(isToday ? .label : .body)
                    .foregroundStyle(isSelected ? onSelected : Color.ink)
                Circle()
                    .fill(loggedDays.contains(day) ? (isSelected ? onSelected : Flow.fuel.solid) : .clear)
                    .frame(width: 5, height: 5)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(isSelected ? accent ?? .ink : .clear, in: .rect(cornerRadius: Radius.control))
            .overlay {
                if isToday && !isSelected {
                    RoundedRectangle(cornerRadius: Radius.control).strokeBorder(Color.borderStrong, lineWidth: 1.5)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(PressableStyle())
        .disabled(!isAvailable)
        .opacity(isAvailable ? 1 : 0.3)
        .accessibilityLabel(day.startDate().formatted(date: .complete, time: .omitted))
        .accessibilityValue(loggedDays.contains(day) ? "Logged" : "")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("calendarDay-\(day.rawValue)")
    }
}
