import SwiftUI

/// How a meal gets logged: the meal form (optionally for one meal, on one day), or the scanner.
enum FoodEntry: Equatable {
    case form(Meal.Kind?, on: DayKey? = nil)
    /// The meal form, opened straight onto a photo estimate.
    case photo
    case scanner
    /// The meal form, opened on a saved meal: a batch, to weigh a share of.
    case saved(SavedMeal)
}

extension View {
    /// Presents the meal form and the barcode scanner, and hands over between them: the form's
    /// "Scan a barcode" opens the scanner, and the scanner's "Type the numbers instead" the form.
    func foodLogging(_ entry: Binding<FoodEntry?>, user: User, onSaved: @escaping () -> Void) -> some View {
        modifier(FoodLoggingModifier(entry: entry, user: user, onSaved: onSaved))
    }
}

private struct FoodLoggingModifier: ViewModifier {
    @Environment(SessionStore.self) private var session
    @Environment(TodayStore.self) private var store
    @Binding var entry: FoodEntry?
    let user: User
    let onSaved: () -> Void

    /// Opens once the current sheet or scanner has closed.
    @State private var next: FoodEntry?

    private struct FormRequest: Identifiable {
        let kind: Meal.Kind?
        let day: DayKey?
        var photo = false
        var saved: SavedMeal?
        var id: String { "\(kind?.rawValue ?? "any")-\(day?.rawValue ?? "today")-\(photo)-\(saved?.id ?? "")" }
    }

    func body(content: Content) -> some View {
        content
            .sheet(item: formRequest, onDismiss: openNext) { request in
                LogMealSheet(
                    savedMeals: user.savedMeals,
                    initialKind: request.kind,
                    initialDay: request.day,
                    usualFoods: store.usualFoods,
                    recentFoods: store.recentFoods,
                    allFoods: store.allFoods,
                    left: leftToday,
                    search: { try await session.api.searchFoods($0) },
                    estimate: { description in try await session.authorized { try await $0.estimateMeal(description, token: $1) } },
                    estimatePhoto: { jpeg, note in try await session.authorized { try await $0.estimateMealPhoto(jpeg, note: note, token: $1) } },
                    startsWithPhoto: request.photo,
                    initialSaved: request.saved,
                    onScan: { next = .scanner; entry = nil },
                    onSave: { try await store.log($0); onSaved() },
                    onPicked: { id in
                        Task { try? await session.authorized { try await $0.foodPicked(id, token: $1) } }
                    }
                )
            }
            .fullScreenCover(isPresented: scannerShown, onDismiss: openNext) {
                ScanView(
                    lookUp: { try await session.api.lookUpBarcode($0) },
                    left: leftToday,
                    fit: { food in
                        let summary = store.summary(goals: user.goals)
                        return FoodFit(adding: food, to: summary,
                                       targets: .today(goals: user.goals, level: summary.readiness.level))
                    },
                    onSave: { try await store.log($0); onSaved() },
                    onTypeInstead: { next = .form(nil, on: nil); entry = nil },
                    onMealPhoto: { next = .photo; entry = nil },
                    readLabel: { jpeg, barcode in
                        try await session.authorized { try await $0.readLabel(jpeg, barcode: barcode, token: $1) }
                    }
                )
            }
    }

    /// Today's calories and protein still to go, against today's targets.
    private var leftToday: Nutrition {
        let summary = store.summary(goals: user.goals)
        let targets = FuelTargets.today(goals: user.goals, level: summary.readiness.level)
        return Nutrition(calories: max(0, Double(targets.calories) - summary.calories),
                         protein: max(0, Double(targets.protein) - summary.protein), carbs: 0, fats: 0)
    }

    private var formRequest: Binding<FormRequest?> {
        Binding {
            switch entry {
            case .form(let kind, let day): FormRequest(kind: kind, day: day)
            case .photo: FormRequest(kind: nil, day: nil, photo: true)
            case .saved(let meal): FormRequest(kind: nil, day: nil, saved: meal)
            default: nil
            }
        } set: { request in
            if request == nil, entry != nil, entry != .scanner { entry = nil }
        }
    }

    private var scannerShown: Binding<Bool> {
        Binding { entry == .scanner } set: { shown in
            if !shown, entry == .scanner { entry = nil }
        }
    }

    private func openNext() {
        guard let next else { return }
        self.next = nil
        entry = next
    }
}
