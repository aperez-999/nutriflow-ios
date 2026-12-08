import SwiftUI

/// One saved plan, laid out to log from: each session or meal logs for today in one tap.
struct PlanDetailView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(TodayStore.self) private var today
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openDestination) private var openDestination
    let planID: String

    @State private var logging: Int?
    @State private var confirmingDelete = false
    @State private var errorMessage: String?

    var body: some View {
        Group {
            if let plan = store.plans.first(where: { $0.id == planID }) {
                content(plan)
            } else {
                Text("This plan was deleted.")
                    .nfFont(.body)
                    .foregroundStyle(.inkMuted)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(.canvas)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func content(_ plan: SavedPlan) -> some View {
        let flow: Flow = plan.kind == .training ? .train : .fuel
        return ScrollView {
            VStack(alignment: .leading, spacing: Space.section) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(plan.title)
                        .nfFont(.title)
                        .foregroundStyle(.ink)
                    Text(meta(plan))
                        .nfFont(.body)
                        .foregroundStyle(.inkMuted)
                }
                if let errorMessage {
                    ErrorNote(message: errorMessage)
                }
                if plan.kind == .training, let library = store.exercises {
                    let load = library.muscleLoad(for: plan.items.flatMap { $0.exercises.map(\.name) })
                    if !load.levels.isEmpty {
                        TargetMusclesPanel(title: "Target muscles", detail: "Across the whole plan", levels: load.levels, counts: load.exercises)
                    }
                }
                ForEach(plan.items.indices, id: \.self) { index in
                    ItemCard(item: plan.items[index], kind: plan.kind, flow: flow, isLogging: logging == index,
                             logged: loggedLine(plan.items[index], kind: plan.kind),
                             onOpen: { openDestination(plan.kind == .meal ? .fuel : .today) }) {
                        log(index, of: plan)
                    }
                }
            }
            .screenPadding()
            .animation(.nfBase, value: plan)
            .errorFeedback(errorMessage)
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu("More", systemImage: "ellipsis.circle") {
                    Button("Delete plan", systemImage: "trash", role: .destructive) { confirmingDelete = true }
                }
                .tint(.ink)
            }
        }
        .confirmationDialog("Delete this plan?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Delete plan", role: .destructive) { delete(plan) }
        } message: {
            Text("Also removed on the website. Your logs stay.")
        }
    }

    private func meta(_ plan: SavedPlan) -> String {
        let made = plan.generatedAt.formatted(.dateTime.month(.wide).day())
        switch plan.kind {
        case .training:
            let minutes = plan.items.reduce(0) { $0 + $1.minutes }
            return "\(plan.items.count) sessions, \(minutes) min in total. Made \(made)."
        case .meal:
            let target = plan.calories.map { " Around \(Int($0).formatted()) kcal." } ?? ""
            return "\(plan.items.count) meals.\(target) Made \(made)."
        }
    }

    private func log(_ index: Int, of plan: SavedPlan) {
        guard logging == nil else { return }
        logging = index
        errorMessage = nil
        Task {
            do {
                try await store.log(itemAt: index, of: plan, into: today)
                let item = plan.items[index]
                Toaster.shared.show(plan.kind == .meal ? "Added to \(item.mealType.rawValue.lowercased())" : "Workout logged")
            } catch {
                errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
            }
            logging = nil
        }
    }

    /// What a logged item became, read from today's log: "Added to Lunch today, 520 kcal".
    private func loggedLine(_ item: PlanItem, kind: SavedPlan.Kind) -> String? {
        guard let id = item.completedRecordId else { return nil }
        switch kind {
        case .meal:
            guard let meal = today.meals.first(where: { $0.id == id }) else { return "Logged" }
            let day = Calendar.current.isDateInToday(meal.date) ? "today" : meal.date.formatted(.dateTime.weekday(.wide))
            return "Added to \(meal.mealType.rawValue) \(day), \(Int(meal.calories.rounded())) kcal"
        case .training:
            guard let workout = today.workouts.first(where: { $0.id == id }) else { return "Logged" }
            let day = Calendar.current.isDateInToday(workout.date) ? "today" : workout.date.formatted(.dateTime.weekday(.wide))
            return "Logged \(day), \(Int(workout.duration)) min, \(Int(workout.caloriesBurned.rounded())) kcal"
        }
    }

    private func delete(_ plan: SavedPlan) {
        Task {
            do {
                try await store.delete(plan)
                dismiss()
            } catch {
                errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
            }
        }
    }
}

/// A session (its focus, length, intensity and exercises) or a meal, with its log button.
private struct ItemCard: View {
    let item: PlanItem
    let kind: SavedPlan.Kind
    let flow: Flow
    let isLogging: Bool
    /// Once logged, what it became.
    let logged: String?
    let onOpen: () -> Void
    let onLog: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    if kind == .meal {
                        Text(item.mealType.rawValue)
                            .nfFont(.label)
                            .foregroundStyle(flow.text)
                    }
                    Text(kind == .training ? item.title : item.foodName)
                        .nfFont(.headline)
                        .foregroundStyle(.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    if kind == .training {
                        Text("\(item.minutes) min, \(item.intensity.rawValue.lowercased()) intensity")
                            .nfFont(.label)
                            .foregroundStyle(flow.text)
                    }
                }
                Spacer(minLength: 8)
                logButton
            }

            if let logged {
                HStack(spacing: 8) {
                    Text(logged)
                        .nfFont(.caption)
                        .foregroundStyle(.inkMuted)
                    Spacer(minLength: 8)
                    Button(kind == .meal ? "See in Fuel" : "See on Today", action: onOpen)
                        .nfFont(.label)
                        .foregroundStyle(flow.text)
                        .frame(minHeight: 36)
                        .accessibilityIdentifier("openLogged")
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("loggedLine")
            }

            if kind == .training {
                if let summary = item.summary {
                    Text(summary)
                        .nfFont(.body)
                        .foregroundStyle(.inkMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !item.exercises.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(item.exercises.enumerated()), id: \.offset) { index, exercise in
                            if index > 0 { Divider().overlay(Color.border) }
                            HStack {
                                Text(exercise.name)
                                    .nfFont(.label)
                                    .foregroundStyle(.ink)
                                Spacer()
                                if let detail = exercise.detail {
                                    Text(detail)
                                        .nfFont(.caption)
                                        .foregroundStyle(.inkMuted)
                                }
                            }
                            .padding(.vertical, 8)
                        }
                    }
                }
            }
        }
        .panel()
        .overlay(alignment: .leading) {
            if item.isCompleted {
                RoundedRectangle(cornerRadius: Radius.panel).strokeBorder(flow.solid, lineWidth: 1.5)
            }
        }
    }

    @ViewBuilder
    private var logButton: some View {
        if item.isCompleted {
            Label("Logged", systemImage: "checkmark")
                .nfFont(.label)
                .foregroundStyle(flow.text)
                .padding(.horizontal, 12)
                .frame(minHeight: 36)
                .background(flow.subtle, in: .capsule)
                .transition(.scale.combined(with: .opacity))
        } else {
            Button(action: onLog) {
                Group {
                    if isLogging { ProgressView().tint(.onInk) } else { Text("Log") }
                }
                .nfFont(.label)
                .padding(.horizontal, 16)
                .frame(minHeight: 36)
                .accentFill(.capsule)
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel(kind == .training ? "Log \(item.title)" : "Log \(item.foodName)")
        }
    }
}
