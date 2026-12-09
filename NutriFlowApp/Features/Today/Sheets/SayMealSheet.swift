import SwiftUI

/// "Say it": one sentence, typed or said, becomes the foods in it, each logged on its own. A
/// food you've had before keeps your numbers; anything else is an estimate. Each food can be
/// made smaller or bigger, swapped, or taken out, and the sentence changed and read again,
/// before anything is logged.
struct SayMealSheet: View {
    @Environment(\.dismiss) private var dismiss
    let day: DayKey
    /// Every food you've logged, most often first.
    let yours: [Meal]
    let estimate: (String) async throws -> MealEstimate
    /// Logs one food. Called for each, in order.
    let onLog: (NewMeal) async throws -> Void

    @AppStorage(UnitSystem.storageKey) private var system = UnitSystem.current.rawValue
    @State private var kind: Meal.Kind
    @State private var text = ""
    /// What was typed before the microphone started, so what's heard goes after it.
    @State private var typedBefore = ""
    @State private var foods: [SaidFood] = []
    @State private var isReading = false
    @State private var isLogging = false
    @State private var errorMessage: String?
    @State private var dictation = Dictation()
    @FocusState private var isWriting: Bool

    init(kind: Meal.Kind, day: DayKey, yours: [Meal],
         estimate: @escaping (String) async throws -> MealEstimate, onLog: @escaping (NewMeal) async throws -> Void) {
        self.day = day
        self.yours = yours
        self.estimate = estimate
        self.onLog = onLog
        _kind = State(initialValue: kind)
    }

    private var total: Nutrition { foods.reduce(.zero) { $0 + $1.nutrition } }
    private var canRead: Bool { !isReading && text.trimmingCharacters(in: .whitespacesAndNewlines).count >= 3 }

    var body: some View {
        SheetScaffold(title: "Say it", detail: "Each food is logged on its own. Foods you’ve had keep your numbers.") {
            VStack(alignment: .leading, spacing: 20) {
                if let message = errorMessage ?? dictation.errorMessage { ErrorNote(message: message) }

                FormField(label: "What you ate") {
                    HStack(alignment: .center, spacing: 8) {
                        TextField("What you ate", text: $text,
                                  prompt: .placeholder("Two eggs, toast and a coffee for breakfast"), axis: .vertical)
                            .lineLimit(2...4)
                            .padding(.vertical, 12)
                            .focused($isWriting)
                            .submitLabel(.go)
                            .onSubmit(read)
                            .accessibilityIdentifier("sayText")
                        microphone
                    }
                }
                .onChange(of: text) { _, new in text = String(new.prefix(300)) }
                .onChange(of: dictation.heard) { _, heard in
                    text = [typedBefore, heard].filter { !$0.isEmpty }.joined(separator: " ")
                }
                .onChange(of: dictation.isListening) { _, listening in
                    // Read what was said as soon as the speaking stops.
                    if !listening && canRead { read() }
                }

                Button(action: read) {
                    if isReading { ProgressView() } else { Text(foods.isEmpty ? "Read it" : "Read again") }
                }
                .buttonStyle(OutlineButtonStyle())
                .disabled(!canRead)
                .accessibilityIdentifier("readSaid")

                if !foods.isEmpty { list.transition(.nfArrive) }
            }
            .animation(.nfBase, value: foods)
            .errorFeedback(errorMessage)
        } action: {
            Button {
                logAll()
            } label: {
                if isLogging { ProgressView() } else {
                    Text(foods.count == 1 ? "Log 1 food to \(kind.rawValue.lowercased())"
                                          : "Log \(foods.count) foods to \(kind.rawValue.lowercased())")
                }
            }
            .buttonStyle(InkButtonStyle())
            .disabled(foods.isEmpty || isLogging || isReading)
            .accessibilityIdentifier("logSaid")
        }
        .onAppear { isWriting = true }
        .onDisappear { dictation.stop() }
    }

    private var microphone: some View {
        Button {
            if dictation.isListening {
                dictation.stop()
            } else {
                typedBefore = text.trimmingCharacters(in: .whitespacesAndNewlines)
                isWriting = false
                Task { await dictation.start() }
            }
        } label: {
            Image(systemName: dictation.isListening ? "stop.fill" : "mic.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(dictation.isListening ? Color.white : Flow.fuel.text)
                .frame(width: 38, height: 38)
                .background(dictation.isListening ? Flow.fuel.text : Flow.fuel.subtle, in: .circle)
                .symbolEffect(.pulse, isActive: dictation.isListening)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(dictation.isListening ? "Stop listening" : "Say it out loud")
        .accessibilityIdentifier("sayMic")
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                MenuChip(label: "Meal", options: Meal.Kind.allCases, selection: $kind, title: \.rawValue)
                    .accessibilityIdentifier("sayKind")
                Spacer()
            }
            .padding(.bottom, 6)
            ForEach($foods) { $food in
                LineRow(line: food.name, tag: food.yours == nil ? nil : "Yours", baseGrams: food.baseGrams,
                        amount: amount(of: food), calories: food.nutrition.calories, scale: $food.scale) {
                    foods.removeAll { $0.id == food.id }
                }
                .contextMenu { swapButton(for: food) }
                if food != foods.last { RowDivider() }
            }
            RowDivider()
            HStack {
                Text("Total")
                    .nfFont(.headline)
                Spacer()
                Text("\(Int(total.calories.rounded()).formatted()) kcal, \(Int(total.protein.rounded())) g protein")
                    .nfFont(.label)
            }
            .foregroundStyle(.ink)
            .padding(.top, 12)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("saidTotal")
        }
        .panel()
    }

    /// Your numbers or the estimate's, for when a food was matched to the wrong one of yours, or
    /// to one you'd like.
    @ViewBuilder private func swapButton(for food: SaidFood) -> some View {
        if food.yours != nil {
            Button("Use the estimate", systemImage: "arrow.left.arrow.right") { replace(food, with: food.switched(to: nil)) }
        } else if let mine = SaidMeal.match(for: food.estimate.name, in: yours) {
            Button("Use your \(mine.foodName)", systemImage: "arrow.left.arrow.right") { replace(food, with: food.switched(to: mine)) }
        }
    }

    private func replace(_ food: SaidFood, with new: SaidFood) {
        guard let index = foods.firstIndex(where: { $0.id == food.id }) else { return }
        foods[index] = new
    }

    /// Your amount as you logged it ("1 egg", "1 cup, cooked"); otherwise the weight.
    private func amount(of food: SaidFood) -> String {
        if let mine = food.yours, food.scale == 1 { return mine.amountText }
        guard UnitSystem(rawValue: system) == .us, let ounce = PortionUnit.ounce.size else { return "\(Int(food.grams.rounded())) g" }
        return "\((((food.grams / ounce) * 2).rounded() / 2).fieldText) oz"
    }

    private func read() {
        guard canRead else { return }
        dictation.stop()
        isWriting = false
        isReading = true
        errorMessage = nil
        let sentence = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let said = SaidMeal.kind(in: sentence, kinds: Meal.Kind.allCases) { kind = said }
        Task {
            do {
                let estimate = try await estimate(sentence)
                withAnimation(.nfBase) { foods = SaidMeal.foods(from: estimate, yours: yours) }
            } catch {
                errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
            }
            isReading = false
        }
    }

    /// One at a time, each taken off the list once it's in, so trying again after a failure
    /// never logs a food twice.
    private func logAll() {
        isLogging = true
        errorMessage = nil
        Task {
            for food in foods {
                do {
                    try await onLog(food.newMeal(as: kind, on: day))
                    withAnimation(.nfBase) { foods.removeAll { $0.id == food.id } }
                } catch {
                    errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
                    isLogging = false
                    return
                }
            }
            isLogging = false
            dismiss()
        }
    }
}
