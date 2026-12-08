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
    /// Closes the scanner and opens a photo estimate, for a plate rather than a package.
    let onMealPhoto: () -> Void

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
                    modeSwitch
                    Spacer()
                    Button("Close", systemImage: "xmark") { dismiss() }
                        .labelStyle(.iconOnly)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(.black.opacity(0.55), in: .circle)
                }
                .padding(.horizontal, Space.page)

                Spacer()

                VStack(alignment: .leading, spacing: 12) {
                    if case .lookingUp(let code) = stage {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text("Looking up \(code)")
                                .nfFont(.headline)
                                .foregroundStyle(.ink)
                        }
                    } else {
                        Text("Point the camera at a barcode.")
                            .nfFont(.headline)
                            .foregroundStyle(.ink)
                        Text("Hold the barcode in the frame.")
                            .nfFont(.body)
                            .foregroundStyle(.inkMuted)
                    }
                    Button("Type the number instead") { stage = .typing }
                        .buttonStyle(OutlineButtonStyle())
                }
                .padding(Space.page)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.surface, in: .rect(cornerRadius: 16))
                .padding(.horizontal, 12)
                .padding(.bottom, 8)
            }
        }
        .background(.black)
        .haptic(.impact(weight: .medium), trigger: stage) { _, new in
            if case .lookingUp = new { return true }
            return false
        }
    }

    /// Barcode or meal photo: a package scans here; a plate goes to a photo estimate.
    private var modeSwitch: some View {
        HStack(spacing: 2) {
            // Over the camera, which is dark in light and dark mode alike: fixed colors.
            Text("Barcode")
                .nfFont(.label)
                .foregroundStyle(Color.black)
                .padding(.horizontal, 14)
                .frame(height: 36)
                .background(Color.white, in: .capsule)
                .accessibilityAddTraits(.isSelected)
            Button(action: onMealPhoto) {
                Text("Meal photo")
                    .nfFont(.label)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .frame(height: 36)
                    .contentShape(.capsule)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("scanMealPhoto")
        }
        .padding(4)
        .background(.black.opacity(0.55), in: .capsule)
        .environment(\.colorScheme, .dark)
    }

    // MARK: Typing

    private var typingView: some View {
        SheetScaffold(title: "Type the barcode", detail: "The digits under the bars.") {
            VStack(alignment: .leading, spacing: 16) {
                switch camera {
                case .unsupported:
                    Text("No camera here. Type the number instead.")
                        .nfFont(.body)
                        .foregroundStyle(.inkMuted)
                case .denied:
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Camera access is off. Turn it on in Settings, or type the number.")
                            .nfFont(.body)
                            .foregroundStyle(.inkMuted)
                        Button("Open Settings") {
                            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                        }
                        .nfFont(.label)
                        .foregroundStyle(.ink)
                        .underline()
                    }
                case .ready:
                    Button("Scan with the camera instead") { stage = .scanning }
                        .nfFont(.label)
                        .foregroundStyle(.ink)
                        .underline()
                }
                Button("Estimate a meal from a photo instead", action: onMealPhoto)
                    .nfFont(.label)
                    .foregroundStyle(.ink)
                    .underline()
                    .accessibilityIdentifier("scanMealPhoto")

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
                if !portions.hasLabelServing {
                    Label("No serving size on file. Check the amount against the label.", systemImage: "scalemass")
                        .nfFont(.caption)
                        .foregroundStyle(.inkMuted)
                        .accessibilityIdentifier("noServingNote")
                }
                MacroStrip(nutrition: nutrition)
                FoodFitCard(fit: fit(nutrition))
                MenuChip(label: "Meal", options: Meal.Kind.allCases, selection: $mealType, title: \.rawValue)
                Button("Scan something else") {
                    errorMessage = nil
                    stage = camera == .ready ? .scanning : .typing
                }
                .nfFont(.label)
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
        var meal = NewMeal(
            date: DayKey(.now).storedDate(),
            mealType: mealType,
            foodName: food.logName,
            calories: nutrition.calories.rounded(),
            protein: (nutrition.protein * 10).rounded() / 10,
            carbs: (nutrition.carbs * 10).rounded() / 10,
            fats: (nutrition.fats * 10).rounded() / 10
        )
        meal.setExtras(from: nutrition)
        meal.setAmount(portion, of: food.portions)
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
