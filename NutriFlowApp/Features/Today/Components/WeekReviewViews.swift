import SwiftUI

/// Last week on Today, for the first two days of the new one: three of its numbers and a way
/// into the rest.
struct WeekReviewCard: View {
    let review: WeekReview
    let onOpen: () -> Void
    let onHide: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("Last week")
                    .nfFont(.headline)
                    .foregroundStyle(.ink)
                Text(review.period)
                    .nfFont(.caption)
                    .foregroundStyle(.inkMuted)
                Spacer(minLength: 8)
                Button("Hide last week", systemImage: "xmark", action: onHide)
                    .labelStyle(.iconOnly)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.inkMuted)
                    .frame(width: 32, height: 32)
                    .accessibilityIdentifier("hideWeekReview")
            }
            Button(action: onOpen) {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(review.lines.prefix(3)) { line in
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text(line.label)
                                .nfFont(.caption)
                                .foregroundStyle(.inkMuted)
                                .frame(width: 64, alignment: .leading)
                            Text(line.value)
                                .nfFont(.body)
                                .foregroundStyle(.ink)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                            Spacer(minLength: 0)
                        }
                    }
                    if let lift = review.lifts.first {
                        Text(lift)
                            .nfFont(.caption)
                            .foregroundStyle(Flow.train.text)
                    }
                    Text("See the week")
                        .nfFont(.label)
                        .foregroundStyle(.ink)
                        .padding(.top, 4)
                }
                .contentShape(.rect)
            }
            .buttonStyle(PressableStyle())
            .accessibilityIdentifier("openWeekReview")
        }
        .panel()
        .accessibilityIdentifier("weekReview")
    }
}

/// The whole week: each number against the week before, the lifts that went up, and one
/// thing to look at, which the coach can take from there.
struct WeekReviewSheet: View {
    @Environment(\.dismiss) private var dismiss
    let review: WeekReview
    /// Sends the question to the coach; nil hides it.
    var onAsk: ((String) -> Void)?
    var shareImage: Image?

    var body: some View {
        SheetScaffold(title: "Last week", detail: review.period) {
            VStack(alignment: .leading, spacing: 28) {
                if review.lines.isEmpty {
                    Text("Nothing was logged that week.")
                        .nfFont(.body)
                        .foregroundStyle(.inkMuted)
                } else {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(review.lines.enumerated()), id: \.element.id) { index, line in
                            if index > 0 { Divider().overlay(Color.border) }
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(alignment: .firstTextBaseline) {
                                    Text(line.label)
                                        .nfFont(.label)
                                        .foregroundStyle(.inkMuted)
                                    Spacer(minLength: 12)
                                    Text(line.value)
                                        .nfFont(.body)
                                        .foregroundStyle(.ink)
                                        .multilineTextAlignment(.trailing)
                                }
                                if let change = line.change {
                                    Text(change)
                                        .nfFont(.caption)
                                        .foregroundStyle(.inkMuted)
                                        .frame(maxWidth: .infinity, alignment: .trailing)
                                }
                            }
                            .padding(.vertical, 12)
                            .accessibilityElement(children: .combine)
                        }
                    }
                }

                if !review.lifts.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("New bests")
                            .nfFont(.label)
                            .foregroundStyle(.ink)
                        ForEach(review.lifts, id: \.self) { lift in
                            Text(lift)
                                .nfFont(.body)
                                .foregroundStyle(.ink)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("weekLifts")
                }

                if let next = review.next {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("This week")
                            .nfFont(.label)
                            .foregroundStyle(.ink)
                        Text(next.text)
                            .nfFont(.body)
                            .foregroundStyle(.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        if let question = next.question, let onAsk {
                            Button("Ask your coach") {
                                dismiss()
                                onAsk(question)
                            }
                            .nfFont(.label)
                            .foregroundStyle(Flow.train.text)
                            .frame(minHeight: 44)
                            .accessibilityIdentifier("askAboutWeek")
                        }
                    }
                    .panel()
                    .accessibilityIdentifier("weekNext")
                }
            }
        } action: {
            if let shareImage {
                ShareLink(item: shareImage, preview: SharePreview("My week on NutriFlow", image: shareImage)) {
                    Text("Share the week")
                }
                .buttonStyle(OutlineButtonStyle())
            } else {
                Button("Done") { dismiss() }
                    .buttonStyle(InkButtonStyle())
            }
        }
    }
}

extension WeekReview {
    /// Shown on Today on the first two days of a week, unless hidden for that week.
    static let hiddenKey = "weekReviewHidden"

    static func showsOnToday(today: DayKey, weekStart: WeekStart, calendar: Calendar = .current) -> Bool {
        let start = weekStart.start(of: today, calendar: calendar)
        return today <= start.adding(days: 1, calendar: calendar)
    }
}
