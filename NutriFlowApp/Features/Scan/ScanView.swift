import SwiftUI

/// Scan a barcode, see whether the food fits today, and log it. Where the camera can't scan
/// (the Simulator, or camera access turned off), the number under the bars can be typed.
struct ScanView: View {
    enum Stage: Equatable {
        case starting
        case scanning
        case typing
        case lookingUp(String)
        case found(BarcodeFood)
        case notFound(String)
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    let lookUp: (String) async throws -> BarcodeFood
    /// What is left of today's calories and protein, for "fits your day".
    let left: Nutrition
    let fit: (Nutrition) -> FoodFit
    let onSave: (NewMeal) async throws -> Void
    /// Closes the scanner and opens the meal form, for foods the databases don't know.
    let onTypeInstead: () -> Void

    @State private var stage = Stage.starting
    @State private var camera = BarcodeScanner.Availability.ready
    @State private var typedCode = ""
    @State private var portion = Portion(unit: .gram, quantity: 100)
    @State private var mealType = Meal.Kind.forHour(Calendar.current.component(.hour, from: .now))
    @State private var isSaving = false
    @State private var errorMessage: String?

    var body: some View {
        Group {
            switch stage {
            case .starting:
                Color.black.ignoresSafeArea()
            case .scanning, .lookingUp:
                cameraView
            case .typing:
                typingView
            case .found(let food):
                foundView(food)
            case .notFound(let message):
                notFoundView(message)
            }
        }
        .animation(.nfBase, value: stage)
        .task {
            camera = await BarcodeScanner.availability()
            stage = camera == .ready ? .scanning : .typing
        }
    }

    // MARK: Camera

    private var cameraView: some View {
        ZStack {
            BarcodeScanner { code in look(up: code) }
                .ignoresSafeArea()

            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(.white, lineWidth: 3)
                .frame(width: 280, height: 170)
                .accessibilityHidden(true)

            VStack {
                HStack {
                    Spacer()
                    Button("Close", systemImage: "xmark") { dismiss() }
                        .labelStyle(.iconOnly)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(.black.opacity(0.55), in: .circle)
                }
                .padding(.horizontal, 20)

                Spacer()

                VStack(alignment: .leading, spacing: 12) {
                    if case .lookingUp(let code) = stage {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text("Looking up \(code)")
                                .font(.nfHeadline)
                                .foregroundStyle(.ink)
                        }
                    } else {
                        Text("Point the camera at a barcode.")
                            .font(.nfHeadline)
                            .foregroundStyle(.ink)
                        Text("It scans on its own. Then you'll see how it fits today.")
                            .font(.nfBody)
                            .foregroundStyle(.inkMuted)
                    }
                    Button("Type the number instead") { stage = .typing }
                        .buttonStyle(OutlineButtonStyle())
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.surface, in: .rect(cornerRadius: 16))
                .padding(.horizontal, 12)
                .padding(.bottom, 8)
            }
        }
        .background(.black)
        .sensoryFeedback(.impact(weight: .medium), trigger: stage) { _, new in
            if case .lookingUp = new { return true }
            return false
        }
    }

    // MARK: Typing

    private var typingView: some View {
        SheetScaffold(title: "Type the barcode", detail: "The digits under the bars, usually 12 or 13 of them.") {
            VStack(alignment: .leading, spacing: 16) {
                switch camera {
                case .unsupported:
                    Text("This device can't scan with the camera, so type the number instead.")
                        .font(.nfBody)
                        .foregroundStyle(.inkMuted)
                case .denied:
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Camera access is off for NutriFlow. Turn it on in Settings to scan, or type the number.")
                            .font(.nfBody)
                            .foregroundStyle(.inkMuted)
                        Button("Open Settings") {
                            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                        }
                        .font(.nfLabel)
                        .foregroundStyle(.ink)
                        .underline()
                    }
                case .ready:
                    Button("Scan with the camera instead") { stage = .scanning }
                        .font(.nfLabel)
                        .foregroundStyle(.ink)
                        .underline()
                }

                FormField(label: "Barcode", isFocused: true) {
                    TextField("Barcode", text: $typedCode, prompt: .placeholder("e.g. 038000138416"))
                        .keyboardType(.numberPad)
                        .monospacedDigit()
                        .accessibilityIdentifier("barcodeNumber")
                }
            }
        } action: {
            Button("Look it up") { look(up: typedCode) }
                .buttonStyle(InkButtonStyle())
                .disabled(typedCode.wholeMatch(of: /\d{8,14}/) == nil)
                .accessibilityIdentifier("lookUpBarcode")
        }
    }

    // MARK: Found

    private func foundView(_ food: BarcodeFood) -> some View {
        let portions = food.portions
        let nutrition = portions.nutrition(for: portion)
        return SheetScaffold(
            title: food.displayName,
            detail: [food.displayBrand, "from \(food.source)"].compactMap { $0 }.joined(separator: ", ")
        ) {
            VStack(alignment: .leading, spacing: 20) {
                if let errorMessage {
                    ErrorNote(message: errorMessage)
                }
                PortionPicker(portions: portions, portion: $portion, left: left)
                MacroStrip(nutrition: nutrition)
                FoodFitCard(fit: fit(nutrition))
                ChoiceBar(label: "Meal", options: Meal.Kind.allCases, selection: $mealType)
                Button("Scan something else") {
                    errorMessage = nil
                    stage = camera == .ready ? .scanning : .typing
                }
                .font(.nfLabel)
                .foregroundStyle(.ink)
                .underline()
            }
            .errorFeedback(errorMessage)
        } action: {
            Button {
                save(food, nutrition: nutrition)
            } label: {
                if isSaving { ProgressView().tint(.onInk) } else { Text("Log \(portion.description)") }
            }
            .buttonStyle(InkButtonStyle())
            .disabled(isSaving || nutrition.calories <= 0)
            .accessibilityIdentifier("logScanned")
        }
    }

    // MARK: Not found

    private func notFoundView(_ message: String) -> some View {
        SheetScaffold(title: "No match", detail: message) {
            Button(camera == .ready ? "Scan again" : "Try another number") {
                typedCode = ""
                stage = camera == .ready ? .scanning : .typing
            }
            .buttonStyle(OutlineButtonStyle())
        } action: {
            Button("Type the numbers instead", action: onTypeInstead)
                .buttonStyle(InkButtonStyle())
        }
    }

    // MARK: Actions

    private func look(up code: String) {
        stage = .lookingUp(code)
        Task {
            do {
                let food = try await lookUp(code)
                portion = food.portions.defaultPortion()
                stage = .found(food)
            } catch {
                stage = .notFound((error as? APIError)?.message ?? APIError.genericMessage)
            }
        }
    }

    private func save(_ food: BarcodeFood, nutrition: Nutrition) {
        isSaving = true
        errorMessage = nil
        let meal = NewMeal(
            date: DayKey(.now).storedDate(),
            mealType: mealType,
            foodName: food.logName,
            calories: nutrition.calories.rounded(),
            protein: (nutrition.protein * 10).rounded() / 10,
            carbs: (nutrition.carbs * 10).rounded() / 10,
            fats: (nutrition.fats * 10).rounded() / 10
        )
        Task {
            do {
                try await onSave(meal)
                dismiss()
            } catch {
                errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
                isSaving = false
            }
        }
    }
}

/// Calories and macros for the chosen amount, in one row.
private struct MacroStrip: View {
    let nutrition: Nutrition

    var body: some View {
        HStack(spacing: 0) {
            figure("\(Int(nutrition.calories.rounded()))", "kcal")
            divider
            figure(nutrition.protein.fieldText, "g protein")
            divider
            figure(nutrition.carbs.fieldText, "g carbs")
            divider
            figure(nutrition.fats.fieldText, "g fat")
        }
        .padding(.vertical, 12)
        .background(Flow.fuel.subtle, in: .rect(cornerRadius: Radius.panel))
        .accessibilityElement(children: .combine)
    }

    private var divider: some View {
        Rectangle().fill(Flow.fuel.solid.opacity(0.25)).frame(width: 1, height: 32)
    }

    private func figure(_ value: String, _ unit: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.custom("BigShoulders-ExtraBold", size: 26, relativeTo: .title2))
                .foregroundStyle(.ink)
                .monospacedDigit()
                .contentTransition(.numericText())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(unit)
                .font(.nfCaption)
                .foregroundStyle(Flow.fuel.text)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
    }
}
