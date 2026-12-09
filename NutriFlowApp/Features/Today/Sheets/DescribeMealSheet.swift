import PhotosUI
import SwiftUI

/// "Describe it" or "Photo": say what you ate, or show it, get an estimate per item, make any
/// item smaller or bigger (or remove it), and the totals fill the meal form to check and log.
/// Always called an estimate; nothing is logged from here.
struct DescribeMealSheet: View {
    enum Mode: String, Identifiable {
        case words, photo
        var id: String { rawValue }
    }

    @Environment(\.dismiss) private var dismiss
    var mode = Mode.words
    let estimate: (String) async throws -> MealEstimate
    /// A shrunk JPEG and an optional note.
    var estimatePhoto: ((Data, String) async throws -> MealEstimate)?
    /// The meal's name, its totals, and its weight in grams.
    let onUse: (String, Nutrition, Double) -> Void

    private struct Line: Identifiable, Equatable {
        let id = UUID()
        let item: MealEstimate.Item
        /// 1 is the amount described.
        var scale = 1.0

        var grams: Double { item.grams * scale }
        var nutrition: Nutrition { item.nutrition.scaled(by: scale) }
    }

    @AppStorage(UnitSystem.storageKey) private var system = UnitSystem.current.rawValue
    @State private var text = ""
    @State private var title = ""
    @State private var lines: [Line] = []
    @State private var isEstimating = false
    @State private var allowance: Allowance?
    @State private var photo: Data?
    @State private var preview: UIImage?
    @State private var photoItem: PhotosPickerItem?
    @State private var takingPhoto = false
    @State private var errorMessage: String?
    @FocusState private var isWriting: Bool

    private var total: Nutrition {
        lines.reduce(.zero) {
            Nutrition(calories: $0.calories + $1.nutrition.calories, protein: $0.protein + $1.nutrition.protein,
                      carbs: $0.carbs + $1.nutrition.carbs, fats: $0.fats + $1.nutrition.fats)
        }
    }

    private var canEstimate: Bool {
        guard !isEstimating else { return false }
        return mode == .photo ? photo != nil : text.trimmingCharacters(in: .whitespacesAndNewlines).count >= 3
    }

    private var noteLimit: Int { mode == .photo ? 200 : 300 }

    var body: some View {
        SheetScaffold(title: mode == .photo ? "Photo of your meal" : "Describe it",
                      detail: "You check the estimate before it’s logged.") {
            VStack(alignment: .leading, spacing: 20) {
                if let errorMessage { ErrorNote(message: errorMessage) }

                if mode == .photo { photoArea }

                FormField(label: mode == .photo ? "Note (optional)" : "What you ate") {
                    TextField(mode == .photo ? "Note" : "What you ate", text: $text,
                              prompt: .placeholder(mode == .photo ? "What the photo can't show, like oil or sauce"
                                                                  : "Chipotle bowl: chicken, white rice, black beans, guac"),
                              axis: .vertical)
                        .lineLimit(mode == .photo ? 1...3 : 2...4)
                        .padding(.vertical, 12)
                        .focused($isWriting)
                        .submitLabel(.go)
                        .onSubmit(run)
                        .accessibilityIdentifier("describeText")
                }
                .onChange(of: text) { _, new in text = String(new.prefix(noteLimit)) }

                Button(action: run) {
                    if isEstimating {
                        ProgressView()
                    } else {
                        Text(lines.isEmpty ? "Estimate" : "Estimate again")
                    }
                }
                .buttonStyle(OutlineButtonStyle())
                .disabled(!canEstimate)
                .accessibilityIdentifier("estimateMeal")

                if let allowance, allowance.isLow {
                    Text("\(allowance.left) \(allowance.left == 1 ? "estimate" : "estimates") left today")
                        .nfFont(.caption)
                        .foregroundStyle(.inkMuted)
                }

                if !lines.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(title)
                                .nfFont(.headline)
                                .foregroundStyle(.ink)
                            Spacer()
                            Text("Estimate")
                                .nfFont(.caption)
                                .foregroundStyle(Flow.fuel.text)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Flow.fuel.subtle, in: .capsule)
                        }
                        .padding(.bottom, 6)
                        ForEach($lines) { $line in
                            LineRow(line: line.item.name, baseGrams: line.item.grams, amount: amount(line.grams),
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
                            Text("\(Int(total.calories.rounded())) kcal, \(total.protein.fieldText) g protein")
                                .nfFont(.label)
                                .monospacedDigit()
                        }
                        .foregroundStyle(.ink)
                        .padding(.top, 12)
                    }
                    .panel()
                    .transition(.nfArrive)
                }
            }
            .animation(.nfBase, value: lines)
            .errorFeedback(errorMessage)
        } action: {
            Button("Use these numbers") {
                onUse(title, total, lines.reduce(0) { $0 + $1.grams })
                dismiss()
            }
            .buttonStyle(InkButtonStyle())
            .disabled(lines.isEmpty)
            .accessibilityIdentifier("useEstimate")
        }
        .onAppear { isWriting = mode == .words }
        .fullScreenCover(isPresented: $takingPhoto) {
            CameraPicker { use($0) }.ignoresSafeArea()
        }
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                    use(image)
                } else {
                    errorMessage = "That photo couldn’t be opened. Try another one."
                }
                photoItem = nil
            }
        }
    }

    // MARK: Photo

    /// The photo once there is one, with a way to swap it; until then, take one or choose one.
    @ViewBuilder
    private var photoArea: some View {
        if let preview {
            Image(uiImage: preview)
                .resizable()
                .scaledToFill()
                .frame(maxWidth: .infinity)
                .frame(height: 220)
                .clipShape(.rect(cornerRadius: Radius.panel, style: .continuous))
                .overlay(alignment: .topTrailing) {
                    Button {
                        withAnimation(.nfBase) {
                            self.preview = nil
                            photo = nil
                            lines = []
                        }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(width: 32, height: 32)
                            .background(.black.opacity(0.55), in: .circle)
                    }
                    .padding(10)
                    .accessibilityLabel("Remove photo")
                }
                .accessibilityLabel("Your meal photo")
                .accessibilityIdentifier("mealPhotoPreview")
                .transition(.nfArrive)
        } else {
            HStack(spacing: 12) {
                if CameraPicker.isAvailable {
                    Button { takingPhoto = true } label: { PhotoTile(title: "Take a photo", systemImage: "camera") }
                        .buttonStyle(PressableStyle())
                        .accessibilityIdentifier("takePhoto")
                }
                PhotosPicker(selection: $photoItem, matching: .images) {
                    PhotoTile(title: "Choose a photo", systemImage: "photo.on.rectangle")
                }
                .buttonStyle(PressableStyle())
                .accessibilityIdentifier("choosePhoto")
            }
            .transition(.nfArrive)
        }
    }

    private func use(_ image: UIImage) {
        guard let data = MealPhoto.prepared(image) else {
            errorMessage = "That photo couldn’t be used. Try another one."
            return
        }
        errorMessage = nil
        withAnimation(.nfBase) {
            photo = data
            preview = image
            lines = []
        }
    }

    /// "113 g" or "4 oz", in the units the user uses.
    private func amount(_ grams: Double) -> String {
        guard UnitSystem(rawValue: system) == .us, let ounce = PortionUnit.ounce.size else { return "\(Int(grams.rounded())) g" }
        let ounces = ((grams / ounce) * 2).rounded() / 2
        return "\(ounces.fieldText) oz"
    }

    private func run() {
        guard canEstimate else { return }
        isWriting = false
        isEstimating = true
        errorMessage = nil
        Task {
            do {
                let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
                let result: MealEstimate
                if mode == .photo, let photo, let estimatePhoto {
                    result = try await estimatePhoto(photo, words)
                } else {
                    result = try await estimate(words)
                }
                title = result.title
                lines = result.items.map { Line(item: $0) }
                allowance = result.allowance
            } catch {
                errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
            }
            isEstimating = false
        }
    }
}

/// One estimated food: a quarter more or less with the buttons, or tap it to type the amount
/// in grams, ounces, millilitres, fluid ounces or cups. Or remove it.
/// One food of an estimate: its amount and calories, − and + to change it, and the amount
/// typed in when tapped. Shared with "Say it", which tags the foods that are yours.
struct LineRow: View {
    let line: String
    var tag: String? = nil
    /// The amount the estimate was for; `scale` is the share of it eaten.
    let baseGrams: Double
    let amount: String
    let calories: Double
    @Binding var scale: Double
    let onRemove: () -> Void

    @State private var isEditing = false
    @State private var unit = FoodAmountUnit.starting(drink: false)
    @State private var text = ""
    @FocusState private var typing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Button {
                    withAnimation(.nfExpand) { isEditing.toggle() }
                    if isEditing { syncText(); typing = true }
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(line)
                                .nfFont(.label)
                                .foregroundStyle(.ink)
                                .lineLimit(2)
                            if let tag {
                                Text(tag)
                                    .nfFont(.caption)
                                    .foregroundStyle(Flow.fuel.text)
                            }
                        }
                        Text("\(amount), \(Int(calories.rounded())) kcal")
                            .nfFont(.caption)
                            .foregroundStyle(.inkMuted)
                            .underline(isEditing)
                            .contentTransition(.numericText(value: calories))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Changes the amount")
                .accessibilityIdentifier("estimateLine-\(line)")
                StepButton(systemImage: "minus", label: "Less \(line)", isEnabled: scale > 0.25) { scale = max(scale - 0.25, 0.05); syncText() }
                StepButton(systemImage: "plus", label: "More \(line)", isEnabled: scale < 3) { scale += 0.25; syncText() }
                Button(action: onRemove) {
                    Image(systemName: "xmark")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.inkMuted)
                        .frame(width: 32, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Remove \(line)")
            }
            if isEditing {
                HStack(spacing: 8) {
                    TextField("Amount", text: $text)
                        .keyboardType(.decimalPad)
                        .focused($typing)
                        .nfFont(.headline)
                        .padding(.horizontal, 12)
                        .frame(height: 40)
                        .background(.surfaceMuted, in: .rect(cornerRadius: Radius.control))
                        .accessibilityIdentifier("estimateAmount")
                    Menu {
                        Picker("Unit", selection: $unit) {
                            ForEach(FoodAmountUnit.measured) { Text($0.rawValue).tag($0) }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(unit.rawValue)
                            Image(systemName: "chevron.up.chevron.down").font(.caption2.weight(.semibold))
                        }
                        .nfFont(.label)
                        .foregroundStyle(.ink)
                        .padding(.horizontal, 12)
                        .frame(height: 40)
                        .background(.surfaceMuted, in: .rect(cornerRadius: Radius.control))
                    }
                    .accessibilityIdentifier("estimateUnit")
                }
                .transition(.nfArrive)
                .onChange(of: text) { _, new in
                    guard typing, let typed = Double(new.replacingOccurrences(of: ",", with: ".")), typed > 0,
                          let size = unit.size, baseGrams > 0 else { return }
                    scale = min(typed * size / baseGrams, 20)
                }
                .onChange(of: unit) { syncText() }
            }
        }
        .padding(.vertical, 8)
        .haptic(.selection, trigger: scale)
    }

    /// The amount eaten, said in the chosen unit.
    private func syncText() {
        guard let size = unit.size else { return }
        let value = baseGrams * scale / size
        text = ((value * (size >= 28 ? 4 : 1)).rounded() / (size >= 28 ? 4 : 1)).fieldText
    }
}

/// A large tap target for taking or choosing the meal photo.
struct PhotoTile: View {
    let title: String
    let systemImage: String

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: systemImage)
                .font(.system(size: 22, weight: .medium))
                .foregroundStyle(Flow.fuel.text)
            Text(title)
                .nfFont(.label)
                .foregroundStyle(.ink)
        }
        .frame(maxWidth: .infinity, minHeight: 120)
        .background(.surface, in: .rect(cornerRadius: Radius.panel, style: .continuous))
    }
}
