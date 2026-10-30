import SwiftUI

/// Today: the verdict, the next step, and the three flows, as on the website's dashboard.
struct TodayView: View {
    enum Sheet: String, Identifiable {
        case checkIn, readiness, workout, goals
        var id: String { rawValue }
    }

    @Environment(SessionStore.self) private var session
    @Environment(TodayStore.self) private var store
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let user: User

    @State private var sheet: Sheet?
    @State private var tourStop: TourStop?
    @AppStorage private var welcomed: Bool
    @AppStorage private var toured: Bool
    @State private var foodEntry: FoodEntry?
    @State private var savedCount = 0
    @State private var errorMessage: String?

    /// The tour of Today went to the end (not skipped): the tour of the tabs follows.
    var onTourFinished: () -> Void = {}

    init(user: User, onTourFinished: @escaping () -> Void = {}) {
        self.user = user
        self.onTourFinished = onTourFinished
        _welcomed = AppStorage(wrappedValue: false, Onboarding.doneKey(user.id))
        _toured = AppStorage(wrappedValue: false, Onboarding.tourKey(user.id))
    }

    var body: some View {
        let summary = store.summary(goals: user.goals)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.section) {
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
                .screenPadding()
                .redacted(reason: store.phase == .loading ? .placeholder : [])
                .allowsHitTesting(store.phase != .loading)
                .animation(.nfBase, value: store.phase)
                .errorFeedback(errorMessage)
            }
            .background(.canvas)
            .tour($tourStop, onFinish: onTourFinished)
            .onChange(of: tourStop) { _, stop in
                if stop == nil { toured = true }
            }
            .task(id: [welcomed, store.phase == .loaded]) {
                // The tour follows the welcome, once Today has something to point at.
                if welcomed && !toured && store.phase == .loaded && tourStop == nil {
                    try? await Task.sleep(for: .milliseconds(500))
                    withAnimation(.nfBase) { tourStop = .checkIn }
                }
            }
            .refreshable { await store.load() }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Scan a barcode", systemImage: "barcode.viewfinder") { foodEntry = .scanner }
                        .tint(.ink)
                        .disabled(store.phase == .loading)
                }
            }
            .sheet(item: $sheet) { sheet in
                sheetView(sheet, summary: summary)
            }
            .foodLogging($foodEntry, user: user) { savedCount += 1 }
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
                .tourStop(.checkIn)
            ActionButton(title: "Log meal", flow: .fuel, isPrimary: summary.nextStep == .meal) { foodEntry = .form(nil) }
                .tourStop(.logMeal)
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
            Button { sheet = .readiness } label: {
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
            .accessibilityLabel("Readiness \(summary.readiness.score) of 100, \(summary.readiness.level.verdict). See why.")
            .accessibilityIdentifier("readinessCard")
            .tourStop(.readiness)

            // Today's targets: the verdict may have moved them (see FuelTargets).
            let targets = FuelTargets.today(goals: goals, level: summary.readiness.level)
            // Side by side, stacked from the larger text sizes up.
            let tiles = Group {
                FlowTile(
                    flow: .fuel,
                    label: "Fuel today",
                    value: Int(summary.calories.rounded()),
                    unit: "/ \(targets.calories.formatted()) kcal",
                    fraction: targets.calories > 0 ? summary.calories / Double(targets.calories) : 0,
                    detail: "\(Int(summary.protein.rounded())) of \(targets.protein) g protein"
                )
                FlowTile(
                    flow: .train,
                    label: "This week",
                    value: summary.weeklyWorkouts,
                    unit: "/ \(goals.weeklyWorkouts) sessions",
                    fraction: goals.weeklyWorkouts > 0 ? Double(summary.weeklyWorkouts) / Double(goals.weeklyWorkouts) : 0,
                    detail: summary.weeklyWorkouts >= goals.weeklyWorkouts
                        ? "Week goal hit"
                        : "\(goals.weeklyWorkouts - summary.weeklyWorkouts) to go"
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
            : summary.calories >= Double(FuelTargets.today(goals: goals, level: summary.readiness.level).calories) * 0.9
                ? "On target" : "In progress"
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
            PlanRow(flow: .fuel, advice: summary.plan.fuel, status: fuelStatus)
            RowDivider()
            PlanRow(flow: .train, advice: summary.plan.train,
                    status: "\(summary.plan.workoutIntensity) intensity today. \(trainStatus).")
            RowDivider()
            PlanRow(flow: .recover, advice: summary.plan.recover,
                    status: summary.checkIn == nil ? "Check-in pending" : "Checked in")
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
                    detail: [workout.type.rawValue, workout.intensity.map { "\($0.rawValue) intensity" },
                             workout.isFromHealth ? "from Apple Health" : nil]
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

    // MARK: Sheets

    @ViewBuilder
    private func sheetView(_ sheet: Sheet, summary: DaySummary) -> some View {
        switch sheet {
        case .readiness:
            ReadinessSheet(readiness: summary.readiness, checkIn: summary.checkIn) { self.sheet = .checkIn }
        case .checkIn:
            CheckInSheet(
                checkIn: summary.checkIn ?? .starting(on: store.today),
                isUpdate: summary.checkIn != nil,
                health: store.health,
                preview: { Readiness(meals: store.meals, workouts: store.workouts, checkIn: $0) },
                onSave: {
                    try await store.save($0)
                    savedCount += 1
                },
                savedWeightKg: store.todaysWeight?.kg,
                onSaveWeight: { kg, fromHealth in try await store.saveWeight(kg: kg, fromHealth: fromHealth) }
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
        summary.checkIn == nil ? "Your logs only. Check in to add how you feel." : "Your logs and today’s check-in. See why."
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
