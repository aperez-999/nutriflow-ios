import SwiftUI

/// One saved plan, laid out to log from: each session or meal logs for today in one tap.
struct PlanDetailView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(TodayStore.self) private var today
    @Environment(\.dismiss) private var dismiss
    let planID: String

    @State private var logging: Int?
    @State private var loggedCount = 0
    @State private var confirmingDelete = false
    @State private var errorMessage: String?

    var body: some View {
        Group {
            if let plan = store.plans.first(where: { $0.id == planID }) {
                content(plan)
            } else {
                Text("This plan was deleted.")
                    .font(.nfBody)
                    .foregroundStyle(.inkMuted)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(.canvas)
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.success, trigger: loggedCount)
    }

    private func content(_ plan: SavedPlan) -> some View {
        let flow: Flow = plan.kind == .training ? .train : .fuel
        return ScrollView {
            VStack(alignment: .leading, spacing: Space.section) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(plan.title)
                        .font(.nfTitle)
                        .foregroundStyle(.ink)
                    Text(meta(plan))
                        .font(.nfBody)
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
                    ItemCard(item: plan.items[index], kind: plan.kind, flow: flow, isLogging: logging == index) {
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
            Text("It goes from the website too. Sessions and meals you logged stay in your log.")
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
                loggedCount += 1
            } catch {
                errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
            }
            logging = nil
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
    let onLog: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    if kind == .meal {
                        Text(item.mealType.rawValue)
                            .font(.nfLabel)
                            .foregroundStyle(flow.text)
                    }
                    Text(kind == .training ? item.title : item.foodName)
                        .font(.nfHeadline)
                        .foregroundStyle(.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    if kind == .training {
                        Text("\(item.minutes) min, \(item.intensity.rawValue.lowercased()) intensity")
                            .font(.nfLabel)
                            .foregroundStyle(flow.text)
                    }
                }
                Spacer(minLength: 8)
                logButton
            }

            if kind == .training {
                if let summary = item.summary {
                    Text(summary)
                        .font(.nfBody)
                        .foregroundStyle(.inkMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !item.exercises.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(item.exercises.enumerated()), id: \.offset) { index, exercise in
                            if index > 0 { Divider().overlay(Color.border) }
                            HStack {
                                Text(exercise.name)
                                    .font(.nfLabel)
                                    .foregroundStyle(.ink)
                                Spacer()
                                if let detail = exercise.detail {
                                    Text(detail)
                                        .font(.nfCaption)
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
                .font(.nfLabel)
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
                .font(.nfLabel)
                .foregroundStyle(.onInk)
                .padding(.horizontal, 16)
                .frame(minHeight: 36)
                .background(.ink, in: .capsule)
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel(kind == .training ? "Log \(item.title)" : "Log \(item.foodName)")
        }
    }
}
