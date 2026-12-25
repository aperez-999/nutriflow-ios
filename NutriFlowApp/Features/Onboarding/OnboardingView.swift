import SwiftUI

/// Whether an account has been through the welcome on this phone.
enum Onboarding {
    static func doneKey(_ userID: String) -> String { "onboarded.\(userID)" }

    /// True the first time an account signs in on this phone.
    static func needsWelcome(_ userID: String, defaults: UserDefaults = .standard) -> Bool {
        #if DEBUG
        // UI tests start in the app; a test of the welcome itself leaves this out.
        if CommandLine.arguments.contains("-skipOnboarding") {
            defaults.set(true, forKey: doneKey(userID))
        }
        #endif
        return !defaults.bool(forKey: doneKey(userID))
    }
}

/// The welcome: how NutriFlow works on one page, then what makes the app yours from the first
/// day: what you're training for, your body, how you train, your daily targets (worked out from
/// the rest), and reminders. Every page can be skipped. A short tour of Today follows.
struct OnboardingView: View {
    @Environment(SessionStore.self) private var session
    @Environment(TodayStore.self) private var today
    let user: User
    let onFinish: () -> Void

    private enum Page: Int, CaseIterable { case how, goal, body, training, targets, reminders }

    @State private var page = Page.how
    @State private var goal: String?
    // The body, with a start to move from; saved only when changed.
    @State private var heightCm: Int
    @State private var weightKg: Double
    @State private var birthYear: Int
    @State private var sex: User.Body.Sex?
    @State private var bodyChanged = false
    @State private var weekly: Int
    @State private var split: String?
    @AppStorage(SessionTime.storageKey) private var trainingTime = ""
    @State private var calories: Int
    @State private var protein: Int
    /// Set once a target is changed by hand: the body and goal stop moving it.
    @State private var targetsChanged = false
    @State private var remindersOn = false
    @State private var healthOn = false
    @State private var isFinishing = false

    init(user: User, onFinish: @escaping () -> Void) {
        self.user = user
        self.onFinish = onFinish
        _goal = State(initialValue: user.about.goal)
        _heightCm = State(initialValue: Int((user.body.heightCm ?? 170).rounded()))
        _weightKg = State(initialValue: user.body.weightKg ?? 70)
        _birthYear = State(initialValue: user.body.birthYear ?? 1995)
        _sex = State(initialValue: user.body.sex)
        _bodyChanged = State(initialValue: !user.body.isEmpty)
        _weekly = State(initialValue: user.goals.weeklyWorkouts)
        _split = State(initialValue: user.coachStyle.split)
        _calories = State(initialValue: user.goals.dailyCalories)
        _protein = State(initialValue: user.goals.dailyProtein)
    }

    private var bodyDraft: User.Body {
        User.Body(heightCm: Double(heightCm), weightKg: (weightKg * 10).rounded() / 10, birthYear: birthYear, sex: sex, goalKg: user.body.goalKg)
    }

    /// Targets from the body, the goal and the sessions a week; nil until the body is given.
    private var suggestion: TargetSuggestion? {
        guard bodyChanged else { return nil }
        var goals = user.goals
        goals.weeklyWorkouts = weekly
        var about = user.about
        about.goal = goal
        return TargetSuggestion(body: bodyDraft, goals: goals, about: about)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                ProgressDots(count: Page.allCases.count, current: page.rawValue)
                Spacer()
                // Hidden on the last page, where Start does the same; its space stays so nothing moves.
                Button("Skip", action: finish)
                    .nfFont(.label)
                    .foregroundStyle(.inkMuted)
                    .opacity(page == .reminders ? 0 : 1)
                    .disabled(page == .reminders)
                    .accessibilityHidden(page == .reminders)
                    .accessibilityIdentifier("skipWelcome")
            }
            .padding(.horizontal, 24)
            .padding(.top, 12)

            TabView(selection: $page) {
                HowPage(name: user.username).tag(Page.how)
                GoalPage(goal: $goal).tag(Page.goal)
                PageLayout(title: "About you", detail: "For your daily targets. Kept to your account.") {
                    BodyFields(heightCm: $heightCm, weightKg: $weightKg, birthYear: $birthYear, sex: $sex)
                }
                .tag(Page.body)
                TrainingPage(weekly: $weekly, split: $split, trainingTime: $trainingTime).tag(Page.training)
                TargetsPage(calories: $calories, protein: $protein, explanation: suggestion?.explanation,
                            onChange: { targetsChanged = true })
                    .tag(Page.targets)
                RemindersPage(remindersOn: $remindersOn, healthOn: $healthOn).tag(Page.reminders)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .animation(.nfBase, value: page)

            Button(action: next) {
                if isFinishing { ProgressView().tint(.onInk) } else { Text(page == .reminders ? "Start" : "Next") }
            }
            .buttonStyle(InkButtonStyle())
            .disabled(isFinishing)
            .padding(.horizontal, 24)
            .padding(.bottom, 16)
            .accessibilityIdentifier("welcomeNext")
        }
        .themedBackground()
        .haptic(.selection, trigger: page)
        .onChange(of: [heightCm, birthYear]) { bodyChanged = true }
        .onChange(of: weightKg) { bodyChanged = true }
        .onChange(of: sex) { bodyChanged = true }
        // The targets follow the body, goal and sessions until they're set by hand.
        .onChange(of: suggestion, initial: true) { _, suggestion in
            guard let suggestion, !targetsChanged else { return }
            calories = suggestion.calories
            protein = suggestion.protein
        }
    }

    private func next() {
        if let following = Page(rawValue: page.rawValue + 1) {
            page = following
        } else {
            finish()
        }
    }

    /// Saves what was set and leaves for Today, where the tour starts.
    private func finish() {
        isFinishing = true
        Task {
            if goal != user.about.goal {
                var about = user.about
                about.goal = goal
                try? await session.updateAbout(about)
            }
            if bodyChanged && bodyDraft != user.body {
                try? await session.updateBody(bodyDraft)
            }
            var goals = user.goals
            goals.weeklyWorkouts = weekly
            goals.dailyCalories = calories
            goals.dailyProtein = protein
            if goals != user.goals {
                try? await today.updateGoals(goals)
            }
            if split != user.coachStyle.split {
                var style = user.coachStyle
                style.split = split
                try? await session.updateCoachStyle(style)
            }
            await today.planReminders()
            UserDefaults.standard.set(true, forKey: Onboarding.doneKey(user.id))
            Tour.start(for: user.id)
            onFinish()
        }
    }
}

// MARK: - Pages

private struct PageLayout<Content: View>: View {
    let title: String
    let detail: String
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(title)
                        .nfFont(.display)
                        .foregroundStyle(.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    Text(detail)
                        .nfFont(.body)
                        .foregroundStyle(.inkMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                content
            }
            .padding(.horizontal, 24)
            .padding(.top, 40)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// The whole app on one page: what you do, and what you get back.
private struct HowPage: View {
    let name: String

    var body: some View {
        PageLayout(title: "Hi \(name).", detail: "Here’s how NutriFlow works.") {
            VStack(alignment: .leading, spacing: 24) {
                row("plus", "Log what you eat",
                    "Search, scan a barcode, or say it in a sentence.")
                row("figure.strengthtraining.traditional", "Write down your workouts",
                    "Like a notebook, or out loud. Last time’s weights come back.")
                row("sun.max", "Tap how you feel each morning",
                    "Today’s session follows from it, and you can change it.")
            }
        }
    }

    private func row(_ icon: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.ink)
                .frame(width: 40, height: 40)
                .background(.themeSurface, in: .circle)
                .overlay(Circle().strokeBorder(.border))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).nfFont(.headline).foregroundStyle(.ink)
                Text(detail).nfFont(.body).foregroundStyle(.inkMuted).fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct GoalPage: View {
    @Binding var goal: String?

    var body: some View {
        PageLayout(title: "What are you training for?",
                   detail: "Your coach and your plans fit around it. You can change it any time in Profile.") {
            VStack(spacing: 10) {
                ForEach(User.About.goals, id: \.self) { option in
                    Button { goal = goal == option ? nil : option } label: {
                        HStack {
                            Text(option).nfFont(.headline)
                            Spacer()
                            if goal == option { Image(systemName: "checkmark").font(.footnote.weight(.bold)) }
                        }
                        .padding(.horizontal, 16)
                        .frame(minHeight: 52)
                        .accentFill(.rect(cornerRadius: Radius.control), isOn: goal == option)
                        .overlay(RoundedRectangle(cornerRadius: Radius.control).strokeBorder(goal == option ? Color.clear : Color.border))
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityAddTraits(goal == option ? .isSelected : [])
                }
            }
            .haptic(.selection, trigger: goal)
        }
    }
}

private struct RemindersPage: View {
    @Binding var remindersOn: Bool
    @Binding var healthOn: Bool
    @State private var note: String?

    var body: some View {
        PageLayout(title: "Reminders, if you want them.",
                   detail: "Each morning until you check in, in the evening only if nothing is logged, and a recap on Sundays.") {
            VStack(alignment: .leading, spacing: 12) {
                Button(action: turnOnReminders) {
                    Label(remindersOn ? "Reminders are on" : "Turn on reminders", systemImage: remindersOn ? "checkmark" : "bell")
                }
                .buttonStyle(OutlineButtonStyle())
                .disabled(remindersOn)
                .accessibilityIdentifier("turnOnReminders")

                if AppleHealth.isAvailable {
                    Button(action: connectHealth) {
                        Label(healthOn ? "Apple Health connected" : "Connect Apple Health", systemImage: healthOn ? "checkmark" : "heart")
                    }
                    .buttonStyle(OutlineButtonStyle())
                    .disabled(healthOn)
                    Text("Sleep and heart rate fill in your check-in, and watch workouts log themselves.")
                        .nfFont(.caption)
                        .foregroundStyle(.inkMuted)
                }

                if let note {
                    Text(note).nfFont(.caption).foregroundStyle(.inkMuted)
                }
                Text("All of this can be changed later in Settings.")
                    .nfFont(.caption)
                    .foregroundStyle(.inkMuted)
                    .padding(.top, 8)
            }
        }
    }

    private func turnOnReminders() {
        Task {
            guard await Reminders.requestPermission() else {
                note = "Notifications are off for NutriFlow. You can turn them on later in the Settings app."
                return
            }
            for reminder in Reminder.allCases {
                UserDefaults.standard.set(true, forKey: reminder.enabledKey)
            }
            remindersOn = true
        }
    }

    private func connectHealth() {
        Task {
            do {
                try await AppleHealth.shared.requestAccess()
                UserDefaults.standard.set(true, forKey: AppleHealth.connectedKey)
                healthOn = true
            } catch {
                note = "Apple Health isn’t available right now. You can connect it later in Settings."
            }
        }
    }
}

/// Sessions a week, the split, and when they usually are.
private struct TrainingPage: View {
    @Binding var weekly: Int
    @Binding var split: String?
    @Binding var trainingTime: String

    var body: some View {
        PageLayout(title: "How do you train?", detail: "Today’s plan follows your split, and meals fit around your sessions.") {
            VStack(alignment: .leading, spacing: 24) {
                GoalStepper(flow: .train, label: "Sessions a week", unit: "", value: $weekly, range: 0...14, step: 1)
                    .panel()
                    .accessibilityIdentifier("welcomeWeekly")
                ChipGroup(label: "Your split") {
                    ForEach(CoachStyle.splits, id: \.self) { option in
                        Chip(title: option, isOn: split == option) { split = split == option ? nil : option }
                    }
                }
                ChoiceBar(label: "Usually train", options: SessionTime.allCases.map(Optional.some),
                          selection: Binding(get: { SessionTime(rawValue: trainingTime) }, set: { trainingTime = $0?.rawValue ?? "" }),
                          title: { $0?.rawValue ?? "" })
            }
            .haptic(.selection, trigger: split)
        }
    }
}

/// Calories and protein a day: worked out from the pages before, and changed with − and +.
private struct TargetsPage: View {
    @Binding var calories: Int
    @Binding var protein: Int
    /// How they were worked out; nil when there was no body to work from.
    let explanation: String?
    let onChange: () -> Void

    var body: some View {
        PageLayout(title: "Your daily targets",
                   detail: explanation ?? "A starting point. Change them here or any time on Fuel.") {
            VStack(spacing: 0) {
                GoalStepper(flow: .fuel, label: "Calories", unit: "kcal",
                            value: Binding(get: { calories }, set: { calories = $0; onChange() }), range: 1200...6000, step: 50)
                    .accessibilityIdentifier("welcomeCalories")
                RowDivider()
                GoalStepper(flow: .fuel, label: "Protein", unit: "g",
                            value: Binding(get: { protein }, set: { protein = $0; onChange() }), range: 20...400, step: 5)
                    .accessibilityIdentifier("welcomeProtein")
            }
            .panel()
        }
    }
}

private struct ProgressDots: View {
    let count: Int
    let current: Int

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<count, id: \.self) { index in
                Capsule()
                    .fill(index == current ? Color.ink : Color.border)
                    .frame(width: index == current ? 20 : 6, height: 6)
            }
        }
        .animation(.nfBase, value: current)
        .accessibilityElement()
        .accessibilityLabel("Page \(current + 1) of \(count)")
    }
}
