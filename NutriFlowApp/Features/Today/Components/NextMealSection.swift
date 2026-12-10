import SwiftUI

/// "Up next" on Today: one plate for the next meal, from foods you've eaten before, why it
/// fits, and one tap to log it. "Something else" goes through the other options. On a day with
/// a session, it first asks once when you usually train.
struct NextMealSection: View {
    let options: [NextMeal]
    /// Nothing logged before today yet: say how this fills in.
    let isNew: Bool
    let asksTrainingTime: Bool
    @Binding var trainingTime: SessionTime?
    /// In the evening: whether tomorrow is a hard day, so tonight leans on carbs.
    var hardTomorrow: Binding<Bool>?
    /// Opens the coach on why this one fits.
    let onAsk: (NextMeal) -> Void
    let onLog: (NextMeal) async -> Void

    @State private var index = 0
    @State private var isLogging = false

    var body: some View {
        SettingsSection(title: "Up next") {
            if asksTrainingTime {
                ChoiceBar(label: "When do you usually train?", options: SessionTime.allCases.map(Optional.some),
                          selection: $trainingTime, title: { $0?.rawValue ?? "" })
                    .padding(.vertical, 14)
                    .accessibilityIdentifier("trainingTime")
                RowDivider()
            }
            if let option = options.isEmpty ? nil : options[index % options.count] {
                suggestion(option)
                if let hardTomorrow {
                    RowDivider()
                    SettingsToggle(title: "Training hard tomorrow", detail: "Tonight leans on carbs", isOn: hardTomorrow)
                        .accessibilityIdentifier("hardTomorrow")
                }
            } else if isNew {
                Text("Log a few meals and this fills in with what you eat")
                    .nfFont(.body)
                    .foregroundStyle(.inkMuted)
                    .padding(.vertical, 14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("upNextEmpty")
            }
        }
        .onChange(of: options.first?.plate) { index = 0 }
    }

    private func suggestion(_ option: NextMeal) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(option.kind.rawValue): \(option.plate.name)")
                    .nfFont(.headline)
                    .foregroundStyle(.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text("\(Int(option.plate.nutrition.calories.rounded()).formatted()) kcal, \(Int(option.plate.nutrition.protein.rounded())) g protein")
                    .nfFont(.caption)
                    .foregroundStyle(.ink)
                Text(option.reason)
                    .nfFont(.caption)
                    .foregroundStyle(.inkMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 14)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("upNext")
            .contentTransition(.opacity)
            RowDivider()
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
                    Button("Something else") {
                        withAnimation(.nfBase) { index += 1 }
                    }
                    .nfFont(.label)
                    .foregroundStyle(.inkMuted)
                    .accessibilityIdentifier("anotherUpNext")
                }
            }
            .frame(minHeight: 48)
        }
        .animation(.nfBase, value: index)
    }
}
