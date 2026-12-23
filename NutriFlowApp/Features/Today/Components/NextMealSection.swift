import SwiftUI

/// "Up next" on Today: plates for the next meal not logged yet, from foods you've eaten before,
/// a swipe apart. Each is a name, its calories and protein, and a few words when there's a
/// reason. One tap logs the one showing. On a day with a session, it first asks once when you
/// usually train.
struct NextMealSection: View {
    let options: [NextMeal]
    let asksTrainingTime: Bool
    @Binding var trainingTime: SessionTime?
    /// In the evening: whether tomorrow is a hard day, so tonight leans on carbs.
    var hardTomorrow: Binding<Bool>?
    /// Opens the coach on why this one fits.
    let onAsk: (NextMeal) -> Void
    let onLog: (NextMeal) async -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var page: Int?
    @State private var isLogging = false

    private var current: NextMeal? {
        options.isEmpty ? nil : options[min(page ?? 0, options.count - 1)]
    }

    var body: some View {
        SettingsSection(title: "Up next") {
            if asksTrainingTime {
                ChoiceBar(label: "When do you usually train?", options: SessionTime.allCases.map(Optional.some),
                          selection: $trainingTime, title: { $0?.rawValue ?? "" })
                    .padding(.vertical, 14)
                    .accessibilityIdentifier("trainingTime")
                RowDivider()
            }
            if let current {
                pager
                    // A new meal (lunch once breakfast is in) arrives fresh, from its first plate.
                    .id(current.kind)
                    .transition(.nfArrive)
                RowDivider()
                actions(current)
                if let hardTomorrow {
                    RowDivider()
                    SettingsToggle(title: "Training hard tomorrow", detail: "Tonight leans on carbs", isOn: hardTomorrow)
                        .accessibilityIdentifier("hardTomorrow")
                }
            }
        }
        .animation(.nfBase, value: options.first?.kind)
        .onChange(of: options.first?.plate) { page = 0 }
    }

    /// The plates side by side, a page each.
    private var pager: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(options.indices, id: \.self) { index in
                    plate(options[index])
                        .containerRelativeFrame(.horizontal)
                        .scrollTransition(.interactive, axis: .horizontal) { content, phase in
                            content.opacity(reduceMotion || phase.isIdentity ? 1 : 0.35)
                        }
                        .id(index)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $page)
        .scrollIndicators(.hidden)
        .haptic(.selection, trigger: page)
    }

    private func plate(_ option: NextMeal) -> some View {
        let calories = Int(option.plate.nutrition.calories.rounded()).formatted()
        let protein = Int(option.plate.nutrition.protein.rounded())
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(option.kind.rawValue)
                    .nfFont(.caption)
                    .foregroundStyle(.inkMuted)
                Spacer(minLength: 8)
                if let note = option.note {
                    Text(note)
                        .nfFont(.caption)
                        .foregroundStyle(Flow.fuel.text)
                        .lineLimit(1)
                }
            }
            Text(option.plate.shortName)
                .nfFont(.headline)
                .foregroundStyle(.ink)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            Text("\(calories) kcal, \(protein) g protein")
                .nfFont(.caption)
                .foregroundStyle(.ink)
                .monospacedDigit()
        }
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(option.kind.rawValue): \(option.plate.name), \(calories) kcal, \(protein) g protein"
                            + (option.note.map { ". \($0)" } ?? ""))
        .accessibilityIdentifier("upNext")
    }

    /// Log the plate showing, ask why, and where you are among the plates.
    private func actions(_ option: NextMeal) -> some View {
        HStack(spacing: 20) {
            Button {
                Task {
                    isLogging = true
                    await onLog(option)
                    isLogging = false
                }
            } label: {
                if isLogging { ProgressView() } else { Text("Log it") }
            }
            .nfFont(.label)
            .foregroundStyle(Flow.fuel.text)
            .disabled(isLogging)
            .accessibilityIdentifier("logUpNext")
            Button("Why this?") { onAsk(option) }
                .nfFont(.label)
                .foregroundStyle(.ink)
                .accessibilityIdentifier("whyUpNext")
            Spacer()
            if options.count > 1 {
                PageDots(count: options.count, current: page ?? 0)
            }
        }
        .frame(minHeight: 48)
    }
}

/// Where you are among the plates: a short bar for the one showing, dots for the rest.
private struct PageDots: View {
    let count: Int
    let current: Int

    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<count, id: \.self) { index in
                Capsule()
                    .fill(index == current ? Color.ink : Color.inkMuted.opacity(0.35))
                    .frame(width: index == current ? 14 : 6, height: 6)
            }
        }
        .animation(.nfBase, value: current)
        .accessibilityElement()
        .accessibilityLabel("Plate \(current + 1) of \(count)")
        .accessibilityHint("Swipe the plate for another")
    }
}
