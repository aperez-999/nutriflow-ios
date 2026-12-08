import SwiftUI

/// Make or change a saved meal: a name and its foods. Foods are added with the same sheet as
/// logging (search, photo, describe, quick add, or a recent food), but nothing is logged.
struct SavedMealSheet: View {
    @Environment(SessionStore.self) private var session
    @Environment(TodayStore.self) private var today
    @Environment(\.dismiss) private var dismiss

    /// The meal being changed; nil makes a new one.
    let meal: SavedMeal?

    @State private var name: String
    @State private var items: [SavedMeal.Item]
    @State private var addingFood = false
    @State private var isSaving = false
    @State private var confirmingDelete = false
    @State private var errorMessage: String?

    /// `items` and `name` start a new meal from foods already in the diary ("Save as a meal").
    init(meal: SavedMeal?, name: String = "", items: [SavedMeal.Item] = []) {
        self.meal = meal
        _name = State(initialValue: meal?.name ?? name)
        _items = State(initialValue: meal?.items ?? items)
    }

    private var total: Nutrition { SavedMeal(name: name, items: items).total }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty && !items.isEmpty && !isSaving
    }

    var body: some View {
        SheetScaffold(title: meal == nil ? "New saved meal" : "Saved meal",
                      detail: "Foods you eat together, logged in one tap.") {
            VStack(alignment: .leading, spacing: 24) {
                if let errorMessage { ErrorNote(message: errorMessage) }

                FormField(label: "Name") {
                    TextField("Name", text: $name, prompt: .placeholder("My usual breakfast"))
                        .accessibilityIdentifier("savedMealName")
                }
                .onChange(of: name) { _, new in name = String(new.prefix(40)) }

                SettingsSection(title: "Foods") {
                    ForEach(items) { item in
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.name)
                                    .nfFont(.label)
                                    .foregroundStyle(.ink)
                                    .lineLimit(2)
                                Text("\(Int(item.calories.rounded())) kcal · \(item.protein.fieldText) g protein")
                                    .nfFont(.caption)
                                    .foregroundStyle(.inkMuted)
                            }
                            Spacer(minLength: 8)
                            Button {
                                withAnimation(.nfExpand) { items.removeAll { $0.id == item.id } }
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(.inkMuted)
                                    .frame(width: 44, height: 44)
                                    .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Remove \(item.name)")
                        }
                        .padding(.vertical, 6)
                        .transition(.nfArrive)
                        RowDivider()
                    }
                    Button { addingFood = true } label: {
                        Label(items.isEmpty ? "Add the first food" : "Add a food", systemImage: "plus")
                            .nfFont(.label)
                            .foregroundStyle(.ink)
                            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .disabled(items.count >= SavedMeal.maxItems)
                    .accessibilityIdentifier("addFoodToSaved")
                }

                if !items.isEmpty {
                    MacroStrip(nutrition: total)
                        .transition(.nfArrive)
                }

                if meal != nil {
                    Button("Delete saved meal", role: .destructive) { confirmingDelete = true }
                        .nfFont(.label)
                        .foregroundStyle(.danger)
                        .frame(maxWidth: .infinity)
                        .accessibilityIdentifier("deleteSavedMeal")
                }
            }
            .animation(.nfExpand, value: items)
            .errorFeedback(errorMessage)
        } action: {
            Button(action: save) {
                if isSaving { ProgressView().tint(.onInk) } else { Text("Save meal") }
            }
            .buttonStyle(InkButtonStyle())
            .disabled(!canSave)
            .accessibilityIdentifier("saveSavedMeal")
        }
        .sheet(isPresented: $addingFood) {
            LogMealSheet(
                purpose: .addFood,
                usualFoods: UsualFoods.from(today.meals),
                recentFoods: UsualFoods.recent(today.meals.filter { DayKey($0.date) <= DayKey(.now) }),
                left: .zero,
                search: { try await session.api.searchFoods($0) },
                estimate: { description in try await session.authorized { try await $0.estimateMeal(description, token: $1) } },
                estimatePhoto: { jpeg, note in try await session.authorized { try await $0.estimateMealPhoto(jpeg, note: note, token: $1) } },
                onScan: {},
                onSave: { food in items.append(SavedMeal.Item(food)) }
            )
        }
        .confirmationDialog("Delete \(meal?.name ?? "this meal")?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive, action: delete)
        } message: {
            Text("Meals already logged stay in your diary.")
        }
    }

    private func save() {
        var list = session.user?.savedMeals ?? []
        let saved = SavedMeal(id: meal?.id ?? UUID().uuidString,
                              name: name.trimmingCharacters(in: .whitespaces), items: items)
        if let index = list.firstIndex(where: { $0.id == saved.id }) {
            list[index] = saved
        } else {
            guard list.count < SavedMeal.maxMeals else {
                errorMessage = "You have \(SavedMeal.maxMeals) saved meals already. Delete one to make room."
                return
            }
            list.append(saved)
        }
        write(list, done: "Meal saved")
    }

    private func delete() {
        write((session.user?.savedMeals ?? []).filter { $0.id != meal?.id }, done: "Meal deleted")
    }

    private func write(_ list: [SavedMeal], done: String) {
        isSaving = true
        errorMessage = nil
        Task {
            do {
                try await session.updateSavedMeals(list)
                Toaster.shared.show(done, systemImage: done == "Meal deleted" ? "trash" : "checkmark.circle.fill")
                dismiss()
            } catch {
                errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
                isSaving = false
            }
        }
    }
}

/// Profile → Saved meals: every saved meal, to change or delete, and a way to make one.
struct SavedMealsView: View {
    @Environment(SessionStore.self) private var session

    @State private var editing: SavedMeal?
    @State private var creating = false

    private var meals: [SavedMeal] { session.user?.savedMeals ?? [] }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.section) {
                Text("Foods you eat together, logged in one tap.")
                    .nfFont(.body)
                    .foregroundStyle(.inkMuted)

                SettingsSection(title: meals.isEmpty ? "None yet" : "\(meals.count) saved") {
                    ForEach(meals) { meal in
                        SettingsRow(title: meal.name, systemImage: "fork.knife", detail: meal.summary) { editing = meal }
                        RowDivider()
                    }
                    Button { creating = true } label: {
                        Label("New saved meal", systemImage: "plus")
                            .nfFont(.label)
                            .foregroundStyle(.ink)
                            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("newSavedMeal")
                }
            }
            .screenPadding()
            .animation(.nfBase, value: meals)
        }
        .background(.canvas)
        .navigationTitle("Saved meals")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editing) { SavedMealSheet(meal: $0) }
        .sheet(isPresented: $creating) { SavedMealSheet(meal: nil) }
    }
}
