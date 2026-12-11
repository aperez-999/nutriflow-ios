import PhotosUI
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
        /// A photo of the label being read, for this barcode.
        case readingLabel(String)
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
    /// Reads a photo of a Nutrition Facts label, for a barcode the databases don't know.
    let readLabel: (Data, String) async throws -> BarcodeFood

    @State private var stage = Stage.starting
    @State private var camera = BarcodeScanner.Availability.ready
    @State private var typedCode = ""
    @State private var portion = Portion(unit: .gram, quantity: 100)
    @State private var mealType = Meal.Kind.forHour(Calendar.current.component(.hour, from: .now))
    @State private var isSaving = false
    @State private var errorMessage: String?
    /// The barcode last looked up, for a label photo of it.
    @State private var code = ""
    @State private var takingLabelPhoto = false
    @State private var labelItem: PhotosPickerItem?
    /// What a product read from its label is called; the user names it.
    @State private var labelName = ""
    /// The product being corrected from its label, whose name the label's numbers keep.
    @State private var correcting: BarcodeFood?

    var body: some View {
        Group {
            switch stage {
            case .starting:
                Color.black.ignoresSafeArea()
            case .scanning, .lookingUp:
                cameraView
            case .readingLabel:
                readingView
            case .typing:
                typingView
            case .found(let food):
                foundView(food)
            case .notFound(let message):
                notFoundView(message)
            }
        }
        .animation(.nfBase, value: stage)
        .fullScreenCover(isPresented: $takingLabelPhoto) {
            CameraPicker { read(label: $0) }
                .ignoresSafeArea()
        }
        .onChange(of: labelItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                    read(label: image)
                }
                labelItem = nil
            }
        }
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
                .background(.themeSurface, in: .rect(cornerRadius: 16))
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
        let unnamed = food.isFromLabel && labelName.trimmingCharacters(in: .whitespaces).isEmpty
        return SheetScaffold(
            title: food.isFromLabel ? (labelName.isEmpty ? "From the label" : labelName) : food.displayName,
            detail: food.isFromLabel ? nil : food.displayBrand
        ) {
            VStack(alignment: .leading, spacing: 20) {
                if let errorMessage {
                    ErrorNote(message: errorMessage)
                }
                SourceLine(food: food, onReadLabel: { takingLabelPhoto = true }, labelPhoto: $labelItem)
                if food.isFromLabel {
                    FormField(label: "Name") {
                        TextField("Name", text: $labelName, prompt: .placeholder("What it's called"))
                            .textInputAutocapitalization(.words)
                            .accessibilityIdentifier("labelFoodName")
                    }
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
            .disabled(isSaving || nutrition.calories <= 0 || unnamed)
            .accessibilityIdentifier("logScanned")
        }
    }

    // MARK: Not found

    /// Not in the databases: add it from a photo of its label (remembered for this barcode),
    /// type or describe it, or scan again.
    private func notFoundView(_ message: String) -> some View {
        SheetScaffold(title: "No match", detail: message) {
            VStack(alignment: .leading, spacing: 20) {
                Text("Add it from a photo of its Nutrition Facts label. You name it, and the next scan finds it.")
                    .nfFont(.body)
                    .foregroundStyle(.inkMuted)
                HStack(spacing: 12) {
                    if CameraPicker.isAvailable {
                        Button { takingLabelPhoto = true } label: { PhotoTile(title: "Photo of the label", systemImage: "camera") }
                            .buttonStyle(PressableStyle())
                            .accessibilityIdentifier("labelPhoto")
                    }
                    PhotosPicker(selection: $labelItem, matching: .images) {
                        PhotoTile(title: "Choose a photo", systemImage: "photo.on.rectangle")
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityIdentifier("chooseLabelPhoto")
                }
                Button(camera == .ready ? "Scan again" : "Try another number") {
                    typedCode = ""
                    stage = camera == .ready ? .scanning : .typing
                }
                .nfFont(.label)
                .foregroundStyle(.ink)
                .underline()
            }
        } action: {
            Button("Type or describe it", action: onTypeInstead)
                .buttonStyle(OutlineButtonStyle())
                .accessibilityIdentifier("typeInstead")
        }
    }

    private var readingView: some View {
        SheetScaffold(title: "Reading the label", detail: nil) {
            HStack(spacing: 12) {
                ProgressView()
                Text("Copying the serving size and numbers…")
                    .nfFont(.body)
                    .foregroundStyle(.inkMuted)
            }
        } action: {
            EmptyView()
        }
    }

    // MARK: Actions

    private func look(up code: String) {
        self.code = code
        // One the user added from its label is theirs: no need to ask the databases.
        if let known = LabelFoods.food(for: code) {
            show(known)
            return
        }
        correcting = nil
        stage = .lookingUp(code)
        Task {
            do {
                show(try await lookUp(code))
            } catch {
                stage = .notFound((error as? APIError)?.message ?? APIError.genericMessage)
            }
        }
    }

    private func show(_ food: BarcodeFood) {
        portion = food.portions.defaultPortion()
        // A label read to correct a product keeps the product's name.
        labelName = food.isFromLabel && food.name.isEmpty ? correcting?.logName ?? "" : food.name
        stage = .found(food)
    }

    private func read(label image: UIImage) {
        guard let jpeg = MealPhoto.prepared(image) else {
            if case .found = stage { errorMessage = "That photo couldn’t be used. Try another one." }
            else { stage = .notFound("That photo couldn’t be used. Try another one.") }
            return
        }
        let barcode = code
        if case .found(let food) = stage, !food.isFromLabel { correcting = food }
        stage = .readingLabel(barcode)
        Task {
            do {
                show(try await readLabel(jpeg, barcode))
            } catch {
                let message = (error as? APIError)?.message ?? APIError.genericMessage
                // Correcting a product: back to it, with what went wrong.
                if let correcting {
                    show(correcting)
                    errorMessage = message
                } else {
                    stage = .notFound(message)
                }
            }
        }
    }

    private func save(_ food: BarcodeFood, nutrition: Nutrition) {
        var food = food
        if food.isFromLabel {
            food.name = labelName.trimmingCharacters(in: .whitespaces)
            LabelFoods.remember(food)
        }
        isSaving = true
        errorMessage = nil
        var meal = NewMeal(
            date: DayKey(.now).storedDate(),
            mealType: mealType,
            foodName: food.isFromLabel ? food.name : food.logName,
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

/// Where a scanned product's numbers come from, in one quiet line, and a way to read them
/// off the package instead: up front when the lookup isn't sure, as a small link otherwise.
/// A label read here is kept for this barcode, so the next scan finds the corrected numbers.
private struct SourceLine: View {
    let food: BarcodeFood
    let onReadLabel: () -> Void
    @Binding var labelPhoto: PhotosPickerItem?

    private var text: String {
        if food.isFromLabel { return "From your photo of the label. Check it against the package" }
        return switch food.check {
        case .agree: "Open Food Facts and USDA have the same numbers"
        case .differ: "Open Food Facts and USDA disagree. These are the numbers that add up, but check the package"
        case .macros: "The listed calories didn’t fit the macros, so they were worked out from them. Check the package"
        case .single, nil: "From \(food.source)"
        }
    }

    private var isUnsure: Bool { food.check?.isUnsure == true }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(text)
                .nfFont(.caption)
                .foregroundStyle(isUnsure ? Color.ink : Color.inkMuted)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("scanSource")
            if !food.isFromLabel {
                Menu {
                    if CameraPicker.isAvailable {
                        Button("Take a photo of the label", systemImage: "camera", action: onReadLabel)
                    }
                    PhotosPicker(selection: $labelPhoto, matching: .images) {
                        Label("Choose a photo", systemImage: "photo.on.rectangle")
                    }
                } label: {
                    Text(isUnsure ? "Read the label instead" : "Numbers off? Read the label")
                        .nfFont(.label)
                        .foregroundStyle(.ink)
                        .underline()
                }
                .accessibilityIdentifier("readLabelInstead")
            }
        }
    }
}
