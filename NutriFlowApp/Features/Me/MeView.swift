import PhotosUI
import SwiftUI

/// Profile: what is about you. Your photo, your rhythm, your goals and body, what your coach knows,
/// and friends. Everything about the app itself is in Settings, behind the gear.
struct MeView: View {
    enum Sheet: String, Identifiable {
        case targets, training, meals, body, about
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
    @State private var choosingPhoto = false
    @State private var photoItem: PhotosPickerItem?
    @State private var isSavingPhoto = false
    @State private var invites: Invites?
    @State private var weekCard: Image?
    @State private var errorMessage: String?

    /// The two weeks being tried, or what the screen is.
    private var patternsDetail: String {
        guard let trying = Experiment(stored: experiment) else { return "What your logs show, and two weeks to try a change" }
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

                    SettingsSection(title: "Goals") {
                        let targets = FuelTargets(goals: user.goals)
                        SettingsRow(title: "Fuel targets", systemImage: "fork.knife",
                                    detail: "\(targets.calories.formatted()) kcal, \(targets.protein) g protein") { sheet = .targets }
                        RowDivider()
                        SettingsRow(title: "Training goal", systemImage: "figure.run",
                                    detail: "\(user.goals.weeklyWorkouts) sessions a week") { sheet = .training }
                        RowDivider()
                        SettingsRow(title: "Meals", systemImage: "list.bullet", detail: user.meals.joined(separator: ", ")) { sheet = .meals }
                            .accessibilityIdentifier("mealsSetting")
                        RowDivider()
                        SettingsRow(title: "Saved meals", systemImage: "bookmark",
                                    detail: user.savedMeals.isEmpty ? "Foods you eat together, in one tap"
                                        : "\(user.savedMeals.count) saved") { showingSavedMeals = true }
                            .accessibilityIdentifier("savedMealsSetting")
                        RowDivider()
                        SettingsRow(title: "Your body", systemImage: "ruler", detail: bodyDetail) { sheet = .body }
                    }

                    SettingsSection(title: "Your logs") {
                        SettingsRow(title: "Patterns", systemImage: "chart.line.uptrend.xyaxis",
                                    detail: patternsDetail) { showingPatterns = true }
                            .accessibilityIdentifier("patternsSetting")
                    }

                    SettingsSection(title: "Your coach") {
                        SettingsRow(title: "About you", systemImage: "person.text.rectangle",
                                    detail: aboutDetail) { sheet = .about }
                        RowDivider()
                        SettingsRow(title: "What your coach remembers", systemImage: "bookmark",
                                    detail: "From your chats. Remove anything.") { showingMemory = true }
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
                    Button("Settings", systemImage: "gearshape") { showingSettings = true }
                        .tint(.ink)
                        .accessibilityIdentifier("settings")
                }
            }
            .navigationDestination(isPresented: $showingSettings) { SettingsView(user: user) }
            .navigationDestination(isPresented: $showingMemory) { CoachMemoryView() }
            .navigationDestination(isPresented: $showingSavedMeals) { SavedMealsView() }
            .navigationDestination(isPresented: $showingPatterns) { PatternsView(user: user) }
            .sheet(item: $sheet) { sheet in
                switch sheet {
                case .targets:
                    TargetsSheet(goals: user.goals) { try await today.updateGoals($0); Toaster.shared.show("Targets saved") }
                case .training:
                    GoalsSheet(goals: user.goals) { try await today.updateGoals($0); Toaster.shared.show("Goal saved") }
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
                case .meals:
                    MealsSheet(meals: user.meals) { try await session.updateMeals($0); await today.load(); Toaster.shared.show("Meals saved") }
                case .about:
                    AboutSheet(about: user.about) { try await session.updateAbout($0); Toaster.shared.show("Saved") }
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
                            .overlay(Circle().strokeBorder(Color.canvas, lineWidth: 2))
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

    /// "Build muscle · Since Mar 2026": what they train for and how long they've been here.
    private var headerDetail: String {
        let since = user.memberSince.map { "Since \($0.formatted(.dateTime.month(.abbreviated).year()))" }
        let parts = [user.about.goal, since].compactMap { $0 }
        return parts.isEmpty ? user.email : parts.joined(separator: ", ")
    }

    /// "178 cm, 76 kg" (or feet and pounds), or what it's for when empty.
    private var bodyDetail: String {
        let body = user.body
        guard let height = body.heightCm, let weight = body.weightKg else { return "Height and weight, for suggested targets" }
        if UnitSystem.current == .us {
            let inches = Int((height / 2.54).rounded())
            return "\(inches / 12) ft \(inches % 12) in, \(Int((weight * 2.20462).rounded())) lb"
        }
        return "\(Int(height.rounded())) cm, \(Int(weight.rounded())) kg"
    }

    /// "Build muscle, vegetarian", or a nudge when it is empty.
    private var aboutDetail: String {
        let about = user.about
        let parts = [about.goal] + about.diet.map { $0.lowercased() }
        let summary = parts.compactMap { $0 }.joined(separator: ", ")
        return summary.isEmpty ? (about.isEmpty ? "Your goal, diet and injuries" : "Saved") : summary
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
                      message: Text("I use NutriFlow to fit my food and training to how I recover each day. Join me:")) {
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
