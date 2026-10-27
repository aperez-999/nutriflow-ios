import SwiftUI

/// Today: the verdict, the next step, and the three flows, as on the website's dashboard.
struct TodayView: View {
    enum Sheet: String, Identifiable {
        case checkIn, meal, workout, goals
        var id: String { rawValue }
    }

    private enum HandOff { case scanner, mealForm }

    @Environment(SessionStore.self) private var session
    @Environment(TodayStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let user: User

    @State private var sheet: Sheet?
    @State private var isScanning = false
    /// Set when one quick action hands over to another (meal form to scanner, or back), so
    /// the second opens once the first has closed.
    @State private var handOff: HandOff?
    @State private var savedCount = 0
    @State private var errorMessage: String?

    var body: some View {
        let summary = store.summary(goals: user.goals)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if case .failed(let message) = store.phase {
                        failure(message)
                    } else {
                        if let errorMessage {
                            ErrorNote(message: errorMessage)
                        }
                        header(summary)
                        actions(summary)
                        tiles(summary)
                        plan(summary)
                        log(summary)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 32)
                .redacted(reason: store.phase == .loading ? .placeholder : [])
                .allowsHitTesting(store.phase != .loading)
                .animation(.nfBase, value: store.phase)
                .errorFeedback(errorMessage)
            }
            .background(.canvas)
            .refreshable { await store.load() }
            .toolbar {
                scanButton
                accountMenu
            }
            .sheet(item: $sheet, onDismiss: { if handOff == .scanner { handOff = nil; isScanning = true } }) { sheet in
                sheetView(sheet, summary: summary)
            }
            .fullScreenCover(isPresented: $isScanning, onDismiss: { if handOff == .mealForm { handOff = nil; sheet = .meal } }) {
                ScanView(
                    lookUp: { try await session.api.lookUpBarcode($0) },
                    fit: { FoodFit(adding: $0, to: store.summary(goals: user.goals), goals: user.goals) },
                    onSave: { try await store.log($0); savedCount += 1 },
                    onTypeInstead: { handOff = .mealForm; isScanning = false }
                )
            }
        }
        .task { await store.load() }
        .onChange(of: scenePhase) { _, phase in
            // A new day may have started while the app was in the background.
            if phase == .active { Task { await store.load() } }
        }
        .sensoryFeedback(.success, trigger: savedCount)
    }

    // MARK: Sections

    private func header(_ summary: DaySummary) -> some View {
        let level = summary.readiness.level
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(Greeting.forHour(Calendar.current.component(.hour, from: .now))), \(user.username).")
                    .font(.nfLabel)
                    .foregroundStyle(.inkMuted)
                Spacer()
                if summary.streak > 0 {
                    Text("\(summary.streak)-day streak")
                        .font(.nfCaption)
                        .foregroundStyle(.ink)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .overlay(Capsule().strokeBorder(.border))
                }
            }
            Text("\(level.verdict).")
                .font(.nfHero)
                .foregroundStyle(level.flow.text)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .contentTransition(.opacity)
                .accessibilityAddTraits(.isHeader)
            Text(summary.readiness.shortRecommendation)
                .font(.nfBody)
                .foregroundStyle(.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .animation(.nfBase, value: level)
    }

    /// One row, stacked from the larger text sizes up.
    private func actions(_ summary: DaySummary) -> some View {
        let buttons = Group {
            ActionButton(title: summary.checkIn == nil ? "Check in" : "Edit check-in", flow: .recover,
                         isPrimary: summary.nextStep == .checkIn) { sheet = .checkIn }
            ActionButton(title: "Log meal", flow: .fuel, isPrimary: summary.nextStep == .meal) { sheet = .meal }
            ActionButton(title: "Log workout", flow: .train, isPrimary: summary.nextStep == .workout) { sheet = .workout }
        }
        return Group {
            if dynamicTypeSize >= .xxLarge {
                VStack(spacing: 8) { buttons }
            } else {
                HStack(spacing: 8) { buttons }
            }
        }
    }

    private func tiles(_ summary: DaySummary) -> some View {
        let goals = user.goals
        return VStack(spacing: 12) {
            Button { sheet = .checkIn } label: {
                HStack(spacing: 16) {
                    ScoreRing(score: summary.readiness.score)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Readiness")
                            .font(.nfLabel)
                            .foregroundStyle(Flow.recover.text)
                        Text(readinessDetail(summary))
                            .font(.nfCaption)
                            .foregroundStyle(.inkMuted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.inkMuted)
                }
                .padding(16)
                .background(Flow.recover.subtle, in: .rect(cornerRadius: Radius.panel))
                .contentShape(.rect)
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel("Readiness \(summary.readiness.score) of 100, \(summary.readiness.level.verdict). Open check-in.")

            // Side by side, stacked from the larger text sizes up.
            let tiles = Group {
                FlowTile(
                    flow: .fuel,
                    label: "Fuel today",
                    value: Int(summary.calories.rounded()),
                    unit: "/ \(goals.dailyCalories.formatted()) kcal",
                    fraction: goals.dailyCalories > 0 ? summary.calories / Double(goals.dailyCalories) : 0,
                    detail: "\(Int(summary.protein.rounded())) of \(goals.dailyProtein) g protein"
                )
                FlowTile(
                    flow: .train,
                    label: "This week",
                    value: summary.weeklyWorkouts,
                    unit: "/ \(goals.weeklyWorkouts) sessions",
                    fraction: goals.weeklyWorkouts > 0 ? Double(summary.weeklyWorkouts) / Double(goals.weeklyWorkouts) : 0,
                    detail: "\(summary.plan.workoutIntensity) intensity today"
                )
            }
            if dynamicTypeSize >= .xxLarge {
                VStack(spacing: 12) { tiles }
            } else {
                HStack(alignment: .top, spacing: 12) { tiles }
            }
        }
    }

    private func plan(_ summary: DaySummary) -> some View {
        let goals = user.goals
        let fuelStatus = summary.calories == 0
            ? "Not started"
            : summary.calories >= Double(goals.dailyCalories) * 0.9 ? "On target" : "In progress"
        let trainStatus = summary.weeklyWorkouts >= goals.weeklyWorkouts
            ? "Week goal hit"
            : "\(max(goals.weeklyWorkouts - summary.weeklyWorkouts, 0)) to go this week"

        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Today’s plan")
                    .font(.nfHeadline)
                    .foregroundStyle(.ink)
                Spacer()
                Button("Edit goals") { sheet = .goals }
                    .font(.nfLabel)
                    .foregroundStyle(.ink)
                    .underline()
            }
            .padding(.bottom, 4)
            PlanRow(flow: .fuel, status: fuelStatus, advice: summary.plan.nutritionSuggestion)
            Divider().overlay(Color.border)
            PlanRow(flow: .train, status: trainStatus,
                    advice: "\(summary.plan.workoutIntensity) intensity today. \(summary.plan.workoutDetail)")
            Divider().overlay(Color.border)
            PlanRow(flow: .recover, status: summary.checkIn == nil ? "Check-in pending" : "Checked in",
                    advice: summary.plan.recoverySuggestion)
        }
        .panel()
    }

    private func log(_ summary: DaySummary) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Today’s log")
                .font(.nfHeadline)
                .foregroundStyle(.ink)
            if summary.meals.isEmpty && summary.workouts.isEmpty {
                Text("Nothing logged yet today. Meals and workouts show up here.")
                    .font(.nfBody)
                    .foregroundStyle(.inkMuted)
                    .padding(.vertical, 6)
            }
            ForEach(summary.workouts) { workout in
                LogRow(
                    flow: .train,
                    title: workout.title,
                    detail: [workout.type.rawValue, workout.intensity.map { "\($0.rawValue) intensity" }]
                        .compactMap { $0 }.joined(separator: ", "),
                    figure: "\(Int(workout.duration)) min"
                ) { delete { try await store.delete(workout) } }
                .transition(.nfArrive)
            }
            ForEach(summary.meals) { meal in
                LogRow(
                    flow: .fuel,
                    title: meal.foodName,
                    detail: "\(meal.mealType.rawValue), \(meal.protein.rounded().fieldText) g protein",
                    figure: "\(Int(meal.calories.rounded())) kcal"
                ) { delete { try await store.delete(meal) } }
                .transition(.nfArrive)
            }
        }
        .panel()
        .animation(.nfBase, value: summary.meals)
        .animation(.nfBase, value: summary.workouts)
    }

    private func failure(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Today didn’t load.")
                .font(.nfTitle)
                .foregroundStyle(.ink)
            ErrorNote(message: message)
            Button("Try again") { Task { await store.load() } }
                .buttonStyle(InkButtonStyle())
        }
        .padding(.top, 24)
    }

    @ToolbarContentBuilder
    private var scanButton: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button("Scan a barcode", systemImage: "barcode.viewfinder") { isScanning = true }
                .tint(.ink)
                .disabled(store.phase == .loading)
        }
    }

    @ToolbarContentBuilder
    private var accountMenu: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Menu("Account", systemImage: "person.crop.circle") {
                Text(user.email)
                Button("Goals", systemImage: "target") { sheet = .goals }
                Button("Sign out", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) {
                    session.signOut()
                }
            }
            .tint(.ink)
        }
    }

    // MARK: Sheets

    @ViewBuilder
    private func sheetView(_ sheet: Sheet, summary: DaySummary) -> some View {
        switch sheet {
        case .checkIn:
            CheckInSheet(
                checkIn: summary.checkIn ?? .starting(on: store.today),
                isUpdate: summary.checkIn != nil,
                preview: { Readiness(meals: store.meals, workouts: store.workouts, checkIn: $0) },
                onSave: { try await store.save($0); savedCount += 1 }
            )
        case .meal:
            LogMealSheet(
                usualFoods: UsualFoods.from(store.meals),
                search: { try await session.api.searchFoods($0) },
                onScan: { handOff = .scanner; self.sheet = nil },
                onSave: { try await store.log($0); savedCount += 1 }
            )
        case .workout:
            LogWorkoutSheet(
                search: { try await session.api.searchExercises($0) },
                onSave: { try await store.log($0); savedCount += 1 }
            )
        case .goals:
            GoalsSheet(goals: user.goals, onSave: { try await store.updateGoals($0); savedCount += 1 })
        }
    }

    // MARK: Helpers

    private func readinessDetail(_ summary: DaySummary) -> String {
        guard let checkIn = summary.checkIn else {
            return "From your logs only. Check in to add how you feel."
        }
        return "Checked in: \(checkIn.sleepHours.fieldText) h sleep, energy \(checkIn.energy) of 5."
    }

    private func delete(_ action: @escaping () async throws -> Void) {
        errorMessage = nil
        Task {
            do {
                try await action()
            } catch {
                errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
            }
        }
    }
}

/// One of Today's three quick actions: a dot in its flow's color, and ink fill for the next step.
private struct ActionButton: View {
    let title: String
    let flow: Flow
    let isPrimary: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(flow.solid)
                    .frame(width: 8, height: 8)
                Text(title)
                    .font(.nfLabel)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 6)
            .foregroundStyle(isPrimary ? Color.onInk : Color.ink)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(isPrimary ? Color.ink : Color.surface, in: .rect(cornerRadius: Radius.control))
            .overlay(RoundedRectangle(cornerRadius: Radius.control).strokeBorder(isPrimary ? Color.clear : Color.border))
        }
        .buttonStyle(PressableStyle())
        .animation(.nfBase, value: isPrimary)
    }
}

enum Greeting {
    static func forHour(_ hour: Int) -> String {
        switch hour {
        case 5..<12: "Good morning"
        case 12..<18: "Good afternoon"
        default: "Good evening"
        }
    }
}
