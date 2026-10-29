import SwiftUI

/// Whether an account has been through the welcome and the tour of Today on this phone.
enum Onboarding {
    static func doneKey(_ userID: String) -> String { "onboarded.\(userID)" }
    static func tourKey(_ userID: String) -> String { "toured.\(userID)" }

    /// True the first time an account signs in on this phone.
    static func needsWelcome(_ userID: String, defaults: UserDefaults = .standard) -> Bool {
        #if DEBUG
        // UI tests start in the app; a test of the welcome itself leaves this out.
        if CommandLine.arguments.contains("-skipOnboarding") {
            defaults.set(true, forKey: doneKey(userID))
            defaults.set(true, forKey: tourKey(userID))
        }
        #endif
        return !defaults.bool(forKey: doneKey(userID))
    }
}

/// The welcome: how NutriFlow works in three short pages, then the two things worth setting up
/// (what you're training for, and reminders). Every page can be skipped.
struct OnboardingView: View {
    @Environment(SessionStore.self) private var session
    @Environment(TodayStore.self) private var today
    let user: User
    let onFinish: () -> Void

    private enum Page: Int, CaseIterable { case verdict, fuel, logging, goal, reminders }

    @State private var page = Page.verdict
    @State private var goal: String?
    @State private var remindersOn = false
    @State private var healthOn = false
    @State private var isFinishing = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                ProgressDots(count: Page.allCases.count, current: page.rawValue)
                Spacer()
                // Hidden on the last page, where Start does the same; its space stays so nothing moves.
                Button("Skip", action: finish)
                    .font(.nfLabel)
                    .foregroundStyle(.inkMuted)
                    .opacity(page == .reminders ? 0 : 1)
                    .disabled(page == .reminders)
                    .accessibilityHidden(page == .reminders)
                    .accessibilityIdentifier("skipWelcome")
            }
            .padding(.horizontal, 24)
            .padding(.top, 12)

            TabView(selection: $page) {
                VerdictPage(name: user.username).tag(Page.verdict)
                FuelPage().tag(Page.fuel)
                LoggingPage().tag(Page.logging)
                GoalPage(goal: $goal).tag(Page.goal)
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
        .background(.canvas)
        .sensoryFeedback(.selection, trigger: page)
    }

    private func next() {
        if let following = Page(rawValue: page.rawValue + 1) {
            page = following
        } else {
            finish()
        }
    }

    /// Saves what was picked (a goal) and leaves; the tour of Today starts from here.
    private func finish() {
        isFinishing = true
        Task {
            if let goal, goal != user.about.goal {
                var about = user.about
                about.goal = goal
                try? await session.updateAbout(about)
            }
            await today.planReminders()
            UserDefaults.standard.set(true, forKey: Onboarding.doneKey(user.id))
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
                        .font(.nfDisplay)
                        .foregroundStyle(.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    Text(detail)
                        .font(.nfBody)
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

private struct VerdictPage: View {
    let name: String

    var body: some View {
        PageLayout(title: "Every morning, a verdict.",
                   detail: "Hi \(name). Check in, and NutriFlow reads your sleep, food and training to call the day.") {
            VStack(alignment: .leading, spacing: 14) {
                verdict(.high, "Go after it. Your body is ready.")
                verdict(.moderate, "Train well, leave a little in reserve.")
                verdict(.low, "Move easy and refuel. It pays off tomorrow.")
            }
        }
    }

    private func verdict(_ level: Readiness.Level, _ line: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            RoundedRectangle(cornerRadius: 3)
                .fill(level.flow.solid)
                .frame(width: 6, height: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(level.verdict).")
                    .font(.nfTitle)
                    .foregroundStyle(level.flow.text)
                Text(line)
                    .font(.nfBody)
                    .foregroundStyle(.ink)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct FuelPage: View {
    var body: some View {
        PageLayout(title: "Food that follows the day.",
                   detail: "Push days get more carbs to train on, recovery days fewer. Protein stays the same, because recovery needs it either way.") {
            VStack(spacing: 12) {
                carbs(.high, "Push day", 240)
                carbs(.moderate, "Steady day", 200)
                carbs(.low, "Recovery day", 170)
            }
            .panel()
        }
    }

    private func carbs(_ level: Readiness.Level, _ label: String, _ grams: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(label).font(.nfLabel).foregroundStyle(level.flow.text)
                Spacer()
                Text("\(grams) g carbs").font(.nfLabel).foregroundStyle(.ink).monospacedDigit()
            }
            FillBar(fraction: Double(grams) / 260, color: level.flow.solid, track: .surfaceMuted, height: 8)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct LoggingPage: View {
    var body: some View {
        PageLayout(title: "Log in seconds.", detail: "However it's easiest in the moment.") {
            VStack(alignment: .leading, spacing: 18) {
                way("magnifyingglass", "Search a food", "Real portions: a banana, a cup of rice, 4 oz.")
                way("barcode.viewfinder", "Scan a barcode", "And see what it does to today before you log it.")
                way("text.bubble", "Describe it", "\"Chipotle bowl with chicken and rice\" becomes numbers to check.")
                way("bubble.left.and.text.bubble.right", "Ask your coach", "It knows your day, your goals and what you told it.")
            }
        }
    }

    private func way(_ icon: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.ink)
                .frame(width: 40, height: 40)
                .background(.surface, in: .circle)
                .overlay(Circle().strokeBorder(.border))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.nfHeadline).foregroundStyle(.ink)
                Text(detail).font(.nfBody).foregroundStyle(.inkMuted).fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct GoalPage: View {
    @Binding var goal: String?

    var body: some View {
        PageLayout(title: "What are you training for?",
                   detail: "Your coach and your plans fit around it. You can change it any time in Me.") {
            VStack(spacing: 10) {
                ForEach(User.About.goals, id: \.self) { option in
                    Button { goal = goal == option ? nil : option } label: {
                        HStack {
                            Text(option).font(.nfHeadline)
                            Spacer()
                            if goal == option { Image(systemName: "checkmark").font(.footnote.weight(.bold)) }
                        }
                        .foregroundStyle(goal == option ? Color.onInk : Color.ink)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 52)
                        .background(goal == option ? Color.ink : Color.surface, in: .rect(cornerRadius: Radius.control))
                        .overlay(RoundedRectangle(cornerRadius: Radius.control).strokeBorder(goal == option ? Color.ink : Color.border))
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityAddTraits(goal == option ? .isSelected : [])
                }
            }
            .sensoryFeedback(.selection, trigger: goal)
        }
    }
}

private struct RemindersPage: View {
    @Binding var remindersOn: Bool
    @Binding var healthOn: Bool
    @State private var note: String?

    var body: some View {
        PageLayout(title: "Stay on track, quietly.",
                   detail: "A nudge to check in each morning, one in the evening only if nothing is logged, and your week on Sundays.") {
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
                    Text("Sleep and heart rate fill in your check-in; watch workouts log themselves.")
                        .font(.nfCaption)
                        .foregroundStyle(.inkMuted)
                }

                if let note {
                    Text(note).font(.nfCaption).foregroundStyle(.inkMuted)
                }
                Text("All of this can be changed later in Settings.")
                    .font(.nfCaption)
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
