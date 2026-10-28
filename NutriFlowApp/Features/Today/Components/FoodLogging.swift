import SwiftUI

/// How a meal gets logged: the meal form (optionally for one meal, on one day), or the scanner.
enum FoodEntry: Equatable {
    case form(Meal.Kind?, on: DayKey? = nil)
    case scanner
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
        var id: String { "\(kind?.rawValue ?? "any")-\(day?.rawValue ?? "today")" }
    }

    func body(content: Content) -> some View {
        content
            .sheet(item: formRequest, onDismiss: openNext) { request in
                LogMealSheet(
                    initialKind: request.kind,
                    initialDay: request.day,
                    usualFoods: UsualFoods.from(store.meals),
                    search: { try await session.api.searchFoods($0) },
                    onScan: { next = .scanner; entry = nil },
                    onSave: { try await store.log($0); onSaved() }
                )
            }
            .fullScreenCover(isPresented: scannerShown, onDismiss: openNext) {
                ScanView(
                    lookUp: { try await session.api.lookUpBarcode($0) },
                    fit: { food in
                        let summary = store.summary(goals: user.goals)
                        return FoodFit(adding: food, to: summary,
                                       targets: .today(goals: user.goals, level: summary.readiness.level))
                    },
                    onSave: { try await store.log($0); onSaved() },
                    onTypeInstead: { next = .form(nil, on: nil); entry = nil }
                )
            }
    }

    private var formRequest: Binding<FormRequest?> {
        Binding {
            if case .form(let kind, let day) = entry { FormRequest(kind: kind, day: day) } else { nil }
        } set: { request in
            if request == nil, case .form = entry { entry = nil }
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
