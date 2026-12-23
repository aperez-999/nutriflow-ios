import SwiftUI

/// Your rhythm: the streak, the best one, this month, and the last five weeks as dots. One
/// missed day doesn't end a streak; a week card to share sits underneath. Nothing logged yet,
/// one line instead.
struct RhythmCard: View {
    let rhythm: Rhythm
    let today: DayKey
    let weekCard: Image?

    @AppStorage(WeekStart.storageKey) private var weekStart = WeekStart.monday

    var body: some View {
        if rhythm.activeDays.isEmpty {
            // A new account: no zeros and no empty grid, just where it starts.
            Text("Nothing logged yet.")
                .nfFont(.body)
                .foregroundStyle(.inkMuted)
                .panel()
        } else {
            filled
        }
    }

    private var filled: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .lastTextBaseline, spacing: 12) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("\(rhythm.current)")
                        .nfFont(.figure)
                        .foregroundStyle(.ink)
                        .contentTransition(.numericText(value: Double(rhythm.current)))
                    Text(rhythm.current == 1 ? "day in a row" : "days in a row")
                        .nfFont(.caption)
                        .foregroundStyle(.inkMuted)
                }
                Spacer()
                stat("\(rhythm.best)", "best")
                stat("\(rhythm.daysThisMonth(today: today))", "this month")
            }

            VStack(spacing: 6) {
                HStack(spacing: 0) {
                    ForEach(weekStart.initials.indices, id: \.self) { index in
                        Text(weekStart.initials[index])
                            .nfFont(.caption)
                            .foregroundStyle(.inkMuted)
                            .frame(maxWidth: .infinity)
                    }
                }
                ForEach(Rhythm.weeks(5, through: today, startingOn: weekStart), id: \.first) { week in
                    HStack(spacing: 0) {
                        ForEach(week, id: \.self) { day in
                            dot(for: day)
                                .frame(maxWidth: .infinity)
                        }
                    }
                }
            }
            .accessibilityHidden(true)

            if let weekCard {
                ShareLink(item: weekCard, preview: SharePreview("My week on NutriFlow", image: weekCard)) {
                    Label("Share your week", systemImage: "square.and.arrow.up")
                        .nfFont(.label)
                        .foregroundStyle(.ink)
                }
                .accessibilityIdentifier("shareWeek")
            }
        }
        .panel()
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(rhythm.current) days in a row, best \(rhythm.best), \(rhythm.daysThisMonth(today: today)) days this month")
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .trailing, spacing: 0) {
            Text(value)
                .nfFont(.headline)
                .foregroundStyle(.ink)
                .monospacedDigit()
            Text(label)
                .nfFont(.caption)
                .foregroundStyle(.inkMuted)
        }
    }

    @ViewBuilder
    private func dot(for day: DayKey) -> some View {
        let logged = rhythm.activeDays.contains(day)
        Circle()
            .fill(day > today ? Color.clear : logged ? Color.ink : Color.surfaceMuted)
            .frame(width: 14, height: 14)
            .overlay(Circle().strokeBorder(day == today ? Color.ink : .clear, lineWidth: 2).padding(-3))
    }
}

/// The week as an image to share: how full each day's fuel bar got, and a mark on the days
/// you trained.
struct WeekCard: View {
    let recap: WeekRecap
    let name: String

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 8) {
                LogoMark(size: 22)
                Text("NutriFlow")
                    .nfFont(.headline)
                    .foregroundStyle(.ink)
            }
            Text("\(name)’s week")
                .nfFont(.display)
                .foregroundStyle(.ink)
                .lineLimit(2)
                .minimumScaleFactor(0.6)

            HStack(alignment: .bottom, spacing: 10) {
                ForEach(recap.days) { day in
                    VStack(spacing: 6) {
                        Circle()
                            .fill(day.trained ? Flow.train.solid : Color.clear)
                            .frame(width: 8, height: 8)
                        // The bar is the day's fuel against its target.
                        let share = day.target > 0 ? min(day.calories / Double(day.target), 1.2) : 0
                        RoundedRectangle(cornerRadius: 4)
                            .fill(day.calories > 0 ? Flow.fuel.solid : Color.border)
                            .frame(height: max(8, 120 * share))
                            .frame(height: 144, alignment: .bottom)
                        Text(day.day.startDate().formatted(.dateTime.weekday(.narrow)))
                            .nfFont(.caption)
                            .foregroundStyle(.inkMuted)
                    }
                    .frame(maxWidth: .infinity)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("\(recap.workouts) \(recap.workouts == 1 ? "workout" : "workouts"), \(recap.logged) of 7 days logged")
                    .nfFont(.headline)
                    .foregroundStyle(.ink)
                Text("\(recap.streak)-day streak")
                    .nfFont(.caption)
                    .foregroundStyle(.inkMuted)
            }
        }
        .padding(28)
        .frame(width: 360)
        .background(Color.canvas)
    }

    /// The card as an image for the share sheet.
    @MainActor static func image(_ recap: WeekRecap, name: String, scheme: ColorScheme) -> Image? {
        let renderer = ImageRenderer(content: WeekCard(recap: recap, name: name).environment(\.colorScheme, scheme))
        renderer.scale = 3
        return renderer.uiImage.map { Image(uiImage: $0) }
    }
}
