import SwiftUI

/// "Up next" on Today: plates for the next meal not logged yet, from foods you've eaten before,
/// a swipe apart. Each is a name, its calories and protein, and a few words when there's a
/// reason. A tap opens the one showing, to check and log. On a day with a session, it first
/// asks once when you usually train.
struct NextMealSection: View {
    let options: [NextMeal]
    let asksTrainingTime: Bool
    @Binding var trainingTime: SessionTime?
    /// Opens the coach on why this one fits.
    let onAsk: (NextMeal) -> Void
    /// Opens the plate, to check the amounts and log it.
    let onOpen: (NextMeal) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var page: Int?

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
                        .scrollTransition(.interactive, axis: .horizontal) { [reduceMotion] content, phase in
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
        .sensoryFeedback(.selection, trigger: page)
    }

    private func plate(_ option: NextMeal) -> some View {
        let calories = Int(option.plate.nutrition.calories.rounded()).formatted()
        let protein = Int(option.plate.nutrition.protein.rounded())
        return Button { onOpen(option) } label: {
            VStack(alignment: .leading, spacing: 4) {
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
            name(option.plate)
            Text("\(calories) kcal, \(protein) g protein")
                .nfFont(.caption)
                .foregroundStyle(.ink)
                .monospacedDigit()
            }
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(PressableStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Opens the plate to check and log")
        .accessibilityLabel("\(option.kind.rawValue): \(option.plate.name), \(calories) kcal, \(protein) g protein"
                            + (option.note.map { ". \($0)" } ?? ""))
        .accessibilityIdentifier("upNext")
    }

    /// The plate's name on one line: the whole name when it fits, else a shorter one, down to
    /// "3 foods". Never cut off; the plate shows every food.
    private func name(_ plate: NextMeal.Plate) -> some View {
        ViewThatFits(in: .horizontal) {
            ForEach([plate.name] + plate.shorterNames, id: \.self) { candidate in
                Text(candidate).lineLimit(1).fixedSize(horizontal: true, vertical: false)
            }
            // One food with a long name: two lines, a little smaller if needed.
            Text(plate.name).lineLimit(2).minimumScaleFactor(0.8)
        }
        .nfFont(.headline)
        .foregroundStyle(.ink)
    }

    /// Open the plate showing, ask why, and where you are among the plates.
    private func actions(_ option: NextMeal) -> some View {
        HStack(spacing: 20) {
            Button("Log it") { onOpen(option) }
                .nfFont(.label)
                .foregroundStyle(Flow.fuel.text)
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
