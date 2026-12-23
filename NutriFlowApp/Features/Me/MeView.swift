import PhotosUI
import SwiftUI

/// Profile: what is about you. Your photo and rhythm, your body and goals, your coach, your logs,
/// and friends. The account and how the app works on this phone are in Settings, behind the gear.
struct MeView: View {
    enum Sheet: String, Identifiable {
        case body, about, targets, training, style, week
        var id: String { rawValue }
    }

    @Environment(SessionStore.self) private var session
    @Environment(TodayStore.self) private var today
    @Environment(\.colorScheme) private var colorScheme
    let user: User

    @State private var sheet: Sheet?
    @State private var showingSettings = false
    @State private var showingMemory = false
    @State private var showingSavedMeals = false
    @State private var showingPatterns = false
    @AppStorage(Experiment.storageKey) private var experiment = ""
    @AppStorage(SessionTime.storageKey) private var trainingTime = ""
    @AppStorage(WaterGoal.storageKey) private var waterGoal = WaterGoal.standard
    @State private var choosingPhoto = false
    @State private var photoItem: PhotosPickerItem?
    @State private var isSavingPhoto = false
    @State private var invites: Invites?
    @State private var weekCard: Image?
    @State private var errorMessage: String?

    /// The two weeks being tried, or what the screen is.
    private var patternsDetail: String? {
        guard let trying = Experiment(stored: experiment) else { return nil }
        if trying.isOver(today: today.today) { return "Two weeks done. See how it went" }
        return "Day \(trying.dayNumber(today: today.today)) of \(Experiment.length): \(trying.kind.title.lowercased())"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.section) {
                    header

                    if let errorMessage {
                        ErrorNote(message: errorMessage)
                    }

                    RhythmCard(rhythm: Rhythm(meals: today.meals, workouts: today.workouts, checkIns: today.checkIns, today: today.today),
                               today: today.today, weekCard: weekCard)

                    SettingsSection(title: "You") {
                        SettingsRow(title: "Your body", systemImage: "ruler", detail: Self.bodyDetail(user.body)) { sheet = .body }
                        RowDivider()
                        SettingsRow(title: "About you", systemImage: "person.text.rectangle",
                                    detail: Self.aboutDetail(user.about)) { sheet = .about }
                    }

                    SettingsSection(title: "Goals") {
                        let targets = FuelTargets(goals: user.goals)
                        SettingsRow(title: "Fuel targets", systemImage: "fork.knife",
                                    detail: "\(targets.calories.formatted()) kcal, \(targets.protein) g protein") { sheet = .targets }
                        RowDivider()
                        SettingsRow(title: "Training goal", systemImage: "figure.run",
                                    detail: "\(user.goals.weeklyWorkouts) sessions a week") { sheet = .training }
                        RowDivider()
                        // For what Today suggests eating before and after a session.
                        ChoiceBar(label: "Usually train", options: SessionTime.allCases.map(Optional.some),
                                  selection: Binding(get: { SessionTime(rawValue: trainingTime) }, set: { trainingTime = $0?.rawValue ?? "" }),
                                  title: { $0?.rawValue ?? "" })
                            .padding(.vertical, 16)
                            .accessibilityIdentifier("settingsTrainingTime")
                        RowDivider()
                        ChoiceBar(label: "Water a day", options: WaterGoal.options, selection: $waterGoal, title: { "\($0) cups" })
                            .padding(.vertical, 16)
                            .accessibilityIdentifier("waterGoal")
                    }

                    SettingsSection(title: "Your coach") {
                        SettingsRow(title: "Coaching style", systemImage: "slider.horizontal.3",
                                    detail: user.coachStyle.summary) { sheet = .style }
                            .accessibilityIdentifier("coachStyleSetting")
                        RowDivider()
                        SettingsRow(title: "What your coach remembers", systemImage: "bookmark",
                                    detail: nil) { showingMemory = true }
                    }

                    SettingsSection(title: "Your logs") {
                        SettingsRow(title: "Patterns", systemImage: "chart.line.uptrend.xyaxis",
                                    detail: patternsDetail) { showingPatterns = true }
                            .accessibilityIdentifier("patternsSetting")
                        RowDivider()
                        SettingsRow(title: "Last week", systemImage: "calendar",
                                    detail: weekReview.lines.first.map { "\($0.value), \(weekReview.period)" } ?? weekReview.period) { sheet = .week }
                            .accessibilityIdentifier("weekReviewSetting")
                        RowDivider()
                        SettingsRow(title: "Saved meals", systemImage: "square.stack",
                                    detail: user.savedMeals.isEmpty ? nil : "\(user.savedMeals.count) saved") { showingSavedMeals = true }
                            .accessibilityIdentifier("savedMealsSetting")
                    }

                    SettingsSection(title: "Friends") {
                        InviteRow(invites: invites)
                    }
                }
                .screenPadding()
                .errorFeedback(errorMessage)
            }
            .themedBackground()
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showingSettings = true } label: {
                        Image(systemName: "gearshape")
                            // A dot while the email isn't confirmed, the one thing in Settings
                            // that needs you.
                            .overlay(alignment: .topTrailing) {
                                if !user.emailVerified {
                                    Circle().fill(Flow.fuel.solid).frame(width: 7, height: 7).offset(x: 3, y: -2)
                                }
                            }
                    }
                    .tint(.ink)
                    .accessibilityLabel(user.emailVerified ? "Settings" : "Settings, email not confirmed")
                    .accessibilityIdentifier("settings")
                }
            }
            .navigationDestination(isPresented: $showingSettings) { SettingsView(user: user) }
            .navigationDestination(isPresented: $showingMemory) { CoachMemoryView() }
            .navigationDestination(isPresented: $showingSavedMeals) { SavedMealsView() }
            .navigationDestination(isPresented: $showingPatterns) { PatternsView(user: user) }
            .sheet(item: $sheet) { sheet in
                switch sheet {
                case .body:
                    BodySheet(user: user) { body in
                        try await session.updateBody(body)
                        Toaster.shared.show("Body saved")
                    } onUseTargets: { body, suggestion in
                        try await session.updateBody(body)
                        var goals = user.goals
                        goals.dailyCalories = suggestion.calories
                        goals.dailyProtein = suggestion.protein
                        try await today.updateGoals(goals)
                        Toaster.shared.show("Targets updated")
                    }
                case .about:
                    AboutSheet(about: user.about) { try await session.updateAbout($0); Toaster.shared.show("Saved") }
                case .style:
                    CoachStyleSheet(style: user.coachStyle) { try await session.updateCoachStyle($0); Toaster.shared.show("Saved") }
                case .targets:
                    TargetsSheet(goals: user.goals) { try await today.updateGoals($0); Toaster.shared.show("Targets saved") }
                case .training:
                    GoalsSheet(goals: user.goals) { try await today.updateGoals($0); Toaster.shared.show("Goal saved") }
                case .week:
                    WeekReviewSheet(review: weekReview, shareImage: weekCard)
                }
            }
            .photosPicker(isPresented: $choosingPhoto, selection: $photoItem, matching: .images)
            .onChange(of: photoItem) { _, item in
                if let item { savePhoto(item) }
            }
            .task { invites = try? await session.authorized { try await $0.invites(token: $1) } }
            .task(id: [today.meals.count, today.workouts.count, today.checkIns.count, colorScheme == .dark ? 1 : 0]) {
                let recap = WeekRecap(meals: today.meals, workouts: today.workouts, checkIns: today.checkIns, goals: user.goals)
                weekCard = WeekCard.image(recap, name: user.username, scheme: colorScheme)
            }
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 16) {
            Menu {
                Button(user.avatarUpdatedAt == nil ? "Add a photo" : "Change photo", systemImage: "photo") { choosingPhoto = true }
                if user.avatarUpdatedAt != nil {
                    Button("Remove photo", systemImage: "trash", role: .destructive, action: removePhoto)
                }
            } label: {
                ProfilePhoto(user: user, size: 76)
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: isSavingPhoto ? "ellipsis" : "camera.fill")
                            .font(.system(size: 11, weight: .bold))
                            .frame(width: 26, height: 26)
                            .accentFill(.circle)
                            .overlay(Circle().strokeBorder(.themeCanvas, lineWidth: 2))
                    }
            }
            .accessibilityLabel("Profile photo")
            .accessibilityIdentifier("profilePhoto")

            VStack(alignment: .leading, spacing: 2) {
                Text(user.username)
                    .nfFont(.title)
                    .foregroundStyle(.ink)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                Text(headerDetail)
                    .nfFont(.caption)
                    .foregroundStyle(.inkMuted)
                    .lineLimit(1)
                    .accessibilityIdentifier("profileDetail")
            }
        }
        .padding(.top, 4)
    }

    // MARK: Details

    /// "178 cm, 76 kg" (or feet and pounds); nothing until both are in.
    static func bodyDetail(_ body: User.Body) -> String? {
        guard let height = body.heightCm, let weight = body.weightKg else { return nil }
        if UnitSystem.current == .us {
            let inches = Int((height / 2.54).rounded())
            return "\(inches / 12) ft \(inches % 12) in, \(Int((weight * 2.20462).rounded())) lb"
        }
        return "\(Int(height.rounded())) cm, \(Int(weight.rounded())) kg"
    }

    /// "Build muscle, vegetarian", or nothing when empty.
    static func aboutDetail(_ about: User.About) -> String? {
        let summary = ([about.goal] + about.diet.map { $0.lowercased() }).compactMap { $0 }.joined(separator: ", ")
        return summary.isEmpty ? (about.isEmpty ? nil : "Saved") : summary
    }

    /// "Build muscle · Since Mar 2026": what they train for and how long they've been here.
    private var headerDetail: String {
        let since = user.memberSince.map { "Since \($0.formatted(.dateTime.month(.abbreviated).year()))" }
        let parts = [user.about.goal, since].compactMap { $0 }
        return parts.isEmpty ? user.email : parts.joined(separator: ", ")
    }

    @AppStorage(WeekStart.storageKey) private var weekStart = WeekStart.monday.rawValue

    private var weekReview: WeekReview {
        WeekReview(meals: today.meals, workouts: today.workouts, checkIns: today.checkIns, weighIns: today.weighIns,
                   goals: user.goals, weekStart: WeekStart(rawValue: weekStart) ?? .monday, today: today.today,
                   us: UnitSystem.current == .us)
    }

    // MARK: Photo

    private func savePhoto(_ item: PhotosPickerItem) {
        isSavingPhoto = true
        errorMessage = nil
        Task {
            defer {
                isSavingPhoto = false
                photoItem = nil
            }
            guard let data = try? await item.loadTransferable(type: Data.self), let jpeg = ProfilePhoto.prepared(data) else {
                errorMessage = "That photo couldn’t be opened. Try another one."
                return
            }
            do {
                try await session.uploadAvatar(jpeg)
                Toaster.shared.show("Photo updated")
            } catch {
                errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
            }
        }
    }

    private func removePhoto() {
        errorMessage = nil
        Task {
            do {
                try await session.deleteAvatar()
            } catch {
                errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
            }
        }
    }
}

/// "Invite a friend": shares your link. Says how many friends joined with it.
private struct InviteRow: View {
    let invites: Invites?

    var body: some View {
        if let invites {
            ShareLink(item: invites.link,
                      subject: Text("Join me on NutriFlow"),
                      message: Text("I log my food and training on NutriFlow. Join me:")) {
                label(detail: invites.joined == 0
                      ? "Share your link"
                      : invites.joined == 1 ? "1 friend joined" : "\(invites.joined) friends joined")
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("inviteFriend")
        } else {
            label(detail: "Getting your link…")
                .opacity(0.5)
        }
    }

    private func label(detail: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "person.badge.plus")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.ink)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text("Invite a friend")
                    .nfFont(.headline)
                    .foregroundStyle(.ink)
                Text(detail)
                    .nfFont(.caption)
                    .foregroundStyle(.inkMuted)
            }
            Spacer()
            Image(systemName: "square.and.arrow.up")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.inkMuted)
        }
        .padding(.vertical, 12)
        .contentShape(.rect)
    }
}
