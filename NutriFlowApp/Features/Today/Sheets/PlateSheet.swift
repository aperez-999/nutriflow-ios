import SwiftUI

/// A plate from Up next before it's logged: each food at the amount you had it last time, to
/// make smaller or bigger or take out, the meal it goes to, and the total. Nothing is logged
/// until "Log".
struct PlateSheet: View {
    /// One food of the plate and how much of last time's amount this time.
    private struct Line: Identifiable, Equatable {
        let id = UUID()
        let meal: Meal
        var scale = 1.0
        var nutrition: Nutrition { meal.nutrition.scaled(by: scale) }
    }

    @Environment(\.dismiss) private var dismiss
    @AppStorage(UnitSystem.storageKey) private var system = UnitSystem.current.rawValue
    let note: String?
    let day: DayKey
    /// Logs one food. Called for each, in order.
    let onLog: (NewMeal) async throws -> Void
    /// Once every food is in.
    let onDone: () -> Void

    @State private var kind: Meal.Kind
    @State private var lines: [Line]
    @State private var isLogging = false
    @State private var errorMessage: String?

    init(option: NextMeal, day: DayKey, onLog: @escaping (NewMeal) async throws -> Void, onDone: @escaping () -> Void) {
        note = option.note
        self.day = day
        self.onLog = onLog
        self.onDone = onDone
        _kind = State(initialValue: option.kind)
        _lines = State(initialValue: option.plate.foods.map { Line(meal: $0) })
    }

    private var total: Nutrition { lines.reduce(.zero) { $0 + $1.nutrition } }

    var body: some View {
        SheetScaffold(title: kind.rawValue) {
            VStack(alignment: .leading, spacing: 20) {
                if let errorMessage { ErrorNote(message: errorMessage) }

                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .firstTextBaseline) {
                        MenuChip(label: "Meal", options: Meal.Kind.allCases, selection: $kind, title: \.rawValue)
                            .accessibilityIdentifier("plateKind")
                        Spacer()
                        if let note {
                            Text(note)
                                .nfFont(.caption)
                                .foregroundStyle(Flow.fuel.text)
                        }
                    }
                    .padding(.bottom, 6)
                    ForEach($lines) { $line in
                        LineRow(line: line.meal.foodName, baseGrams: line.meal.grams ?? 0, amount: amount(of: line),
                                calories: line.nutrition.calories, scale: $line.scale) {
                            lines.removeAll { $0.id == line.id }
                        }
                        if line != lines.last { RowDivider() }
                    }
                    RowDivider()
                    HStack {
                        Text("Total")
                            .nfFont(.headline)
                        Spacer()
                        Text("\(Int(total.calories.rounded()).formatted()) kcal, \(Int(total.protein.rounded())) g protein")
                            .nfFont(.label)
                            .monospacedDigit()
                            .contentTransition(.numericText(value: total.calories))
                    }
                    .foregroundStyle(.ink)
                    .padding(.top, 12)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("plateTotal")
                }
                .panel()
            }
            .animation(.nfBase, value: lines)
            .errorFeedback(errorMessage)
        } action: {
            Button(action: logAll) {
                if isLogging { ProgressView() } else {
                    Text(lines.count == 1 ? "Log 1 food to \(kind.rawValue.lowercased())"
                                          : "Log \(lines.count) foods to \(kind.rawValue.lowercased())")
                }
            }
            .buttonStyle(InkButtonStyle())
            .disabled(lines.isEmpty || isLogging)
            .accessibilityIdentifier("logPlate")
        }
    }

    /// The amount as you logged it ("1 egg", "1 cup, cooked"), then by weight once changed.
    private func amount(of line: Line) -> String {
        guard line.scale != 1 else { return line.meal.amountText }
        guard let grams = line.meal.grams else {
            let amount = line.meal.amountText
            return amount == "1 serving" ? "\(Self.quarters(line.scale)) servings" : "\(Self.quarters(line.scale)) × \(amount)"
        }
        let eaten = grams * line.scale
        if line.meal.unit == "ml" { return "\(Int(eaten.rounded())) ml" }
        guard UnitSystem(rawValue: system) == .us, let ounce = PortionUnit.ounce.size else { return "\(Int(eaten.rounded())) g" }
        return "\((((eaten / ounce) * 2).rounded() / 2).fieldText) oz"
    }

    /// To the nearest quarter, as read: "¾", "1¼", "2".
    static func quarters(_ value: Double) -> String {
        let total = Int((value * 4).rounded())
        let whole = total / 4, part = ["", "¼", "½", "¾"][total % 4]
        return whole == 0 ? (part.isEmpty ? "0" : part) : "\(whole)\(part)"
    }

    /// One at a time, each taken off the list once it's in, so trying again after a failure
    /// never logs a food twice.
    private func logAll() {
        guard !isLogging else { return }
        isLogging = true
        errorMessage = nil
        Task {
            for line in lines {
                do {
                    try await onLog(NewMeal(again: line.meal, scale: line.scale, as: kind, on: day))
                    withAnimation(.nfBase) { lines.removeAll { $0.id == line.id } }
                } catch {
                    errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
                    isLogging = false
                    return
                }
            }
            isLogging = false
            onDone()
            dismiss()
        }
    }
}
