import Charts
import SwiftUI

/// The weekly check-in on Fuel: your weight trend and, once there is enough to go on, what you
/// actually burn and the calories for your goal, with one tap to use them.
struct WeeklyCheckInPanel: View {
    let energy: EnergyBalance?
    let weighIns: [WeighIn]
    let currentTarget: Int
    let onLogWeight: () -> Void
    let onUseTarget: (Int) -> Void

    @AppStorage(UnitSystem.storageKey) private var system = UnitSystem.current.rawValue

    private var units: UnitSystem { UnitSystem(rawValue: system) ?? .metric }

    /// The last four weeks, oldest first.
    private var recent: [WeighIn] {
        let first = DayKey(.now).adding(days: -27)
        return weighIns.filter { $0.dayKey >= first }.sorted { $0.dayKey < $1.dayKey }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("Weekly check-in")
                    .font(.nfHeadline)
                    .foregroundStyle(.ink)
                Spacer()
                Button("Log weight", action: onLogWeight)
                    .font(.nfLabel)
                    .foregroundStyle(.ink)
                    .underline()
                    .accessibilityIdentifier("logWeight")
            }

            if let trend = energy?.trendKg {
                HStack(alignment: .lastTextBaseline, spacing: 8) {
                    Text(WeightUnit.display(trend, system: units))
                        .font(.nfFigure)
                        .foregroundStyle(.ink)
                    if let change = energy?.weeklyChangeKg {
                        Text(WeightUnit.weeklyChange(change, system: units))
                            .font(.nfLabel)
                            .foregroundStyle(.inkMuted)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Weight trend \(WeightUnit.display(trend, system: units))")
            }

            if recent.count >= 2 {
                Chart(recent) { weighIn in
                    LineMark(x: .value("Day", weighIn.dayKey.startDate()), y: .value("Weight", units == .us ? weighIn.kg * WeightUnit.poundsPerKilogram : weighIn.kg))
                        .foregroundStyle(Flow.fuel.solid)
                        .interpolationMethod(.monotone)
                    PointMark(x: .value("Day", weighIn.dayKey.startDate()), y: .value("Weight", units == .us ? weighIn.kg * WeightUnit.poundsPerKilogram : weighIn.kg))
                        .foregroundStyle(Flow.fuel.solid)
                        .symbolSize(18)
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .chartXAxis(.hidden)
                .chartYAxis { AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) }
                .frame(height: 90)
                .accessibilityHidden(true)
            }

            if let energy {
                Text(energy.line)
                    .font(.nfBody)
                    .foregroundStyle(.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("energyLine")

                if energy.isReady, let suggestion = energy.suggestion, suggestion.differs {
                    Button { onUseTarget(suggestion.calories) } label: {
                        Text("Use \(suggestion.calories.formatted()) kcal a day")
                    }
                    .buttonStyle(OutlineButtonStyle())
                    .accessibilityIdentifier("useEnergyTarget")
                    Text("Now \(currentTarget.formatted()) kcal. Your verdict still moves the carbs each day.")
                        .font(.nfCaption)
                        .foregroundStyle(.inkMuted)
                } else if !energy.isReady {
                    VStack(spacing: 8) {
                        progress("Weigh-ins", energy.progress.weighIns, energy.progress.needs.weighIns)
                        progress("Days of food logged", energy.progress.foodDays, energy.progress.needs.foodDays)
                    }
                }
            }
        }
        .panel()
    }

    private func progress(_ label: String, _ value: Int, _ needed: Int) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label).font(.nfCaption).foregroundStyle(.inkMuted)
                Spacer()
                Text("\(min(value, needed)) of \(needed)").font(.nfCaption).foregroundStyle(.ink).monospacedDigit()
            }
            FillBar(fraction: Double(min(value, needed)) / Double(max(needed, 1)), color: Flow.fuel.solid, track: Color.ink.opacity(0.08), height: 6)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Today's weight, typed in the person's units.
struct WeightSheet: View {
    @Environment(\.dismiss) private var dismiss
    let current: Double?
    let onSave: (Double) async throws -> Void

    @AppStorage(UnitSystem.storageKey) private var system = UnitSystem.current.rawValue
    @State private var text = ""
    @State private var isSaving = false
    @State private var errorMessage: String?

    private var units: UnitSystem { UnitSystem(rawValue: system) ?? .metric }

    /// Starts on today's weight, if there is one (set once: the sheet appears again as it resizes).
    init(current: Double?, onSave: @escaping (Double) async throws -> Void) {
        self.current = current
        self.onSave = onSave
        _text = State(initialValue: current.map { WeightUnit.typed(fromKilograms: $0, system: .current).fieldText } ?? "")
    }

    var body: some View {
        SheetScaffold(title: "Today’s weight", detail: "Morning, before breakfast, is the most even. One a day is plenty.") {
            VStack(alignment: .leading, spacing: 16) {
                if let errorMessage { ErrorNote(message: errorMessage) }
                NumberField(label: "Weight", unit: units == .us ? "lb" : "kg", text: $text, identifier: "weightField")
            }
            .errorFeedback(errorMessage)
        } action: {
            Button(action: save) {
                if isSaving { ProgressView().tint(.onInk) } else { Text("Save") }
            }
            .buttonStyle(InkButtonStyle())
            .disabled(isSaving || (text.number ?? 0) <= 0)
            .accessibilityIdentifier("saveWeight")
        }
        .presentationDetents([.medium, .large])
    }

    private func save() {
        guard let typed = text.number, typed > 0 else { return }
        isSaving = true
        errorMessage = nil
        Task {
            do {
                try await onSave((WeightUnit.kilograms(from: typed, system: units) * 10).rounded() / 10)
                dismiss()
            } catch {
                errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
                isSaving = false
            }
        }
    }
}
