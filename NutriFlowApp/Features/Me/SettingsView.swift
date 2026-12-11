import SwiftUI

/// Settings, behind the gear in Me: the account, how the app looks and behaves on this phone,
/// reminders, Apple Health, privacy and security, your data, and the legal pages. Me keeps what is about you.
struct SettingsView: View {
    enum Sheet: String, Identifiable {
        case profile, password, deleteAccount, twoStep
        var id: String { rawValue }
    }

    @Environment(SessionStore.self) private var session
    @Environment(TodayStore.self) private var today
    @Environment(LibraryStore.self) private var library
    @Environment(AppLock.self) private var lock
    let user: User

    @AppStorage(Appearance.storageKey) private var appearance = Appearance.system.rawValue
    @AppStorage(AppTheme.storageKey) private var theme = AppTheme.plain.rawValue
    @AppStorage(UnitSystem.storageKey) private var units = UnitSystem.current.rawValue
    @AppStorage(AppleHealth.connectedKey) private var healthOn = false
    @AppStorage(AppLock.enabledKey) private var lockOn = false
    @AppStorage(TextSize.storageKey) private var textSize = TextSize.standard
    @AppStorage(WeekStart.storageKey) private var weekStart = WeekStart.monday
    @AppStorage(SessionTime.storageKey) private var trainingTime = ""
    @AppStorage(WaterGoal.storageKey) private var waterGoal = WaterGoal.standard
    @AppStorage(Haptics.storageKey) private var hapticsOn = true
    @AppStorage(CardStyle.storageKey) private var cardStyle = CardStyle.soft
    @AppStorage(StartTab.storageKey) private var startTab = StartTab.today
    @AppStorage(TodayCalories.storageKey) private var todayCalories = TodayCalories.eaten
    @AppStorage(Motion.animationsKey) private var animationsOn = true
    @AppStorage(Motion.introKey) private var introOn = true

    @State private var sheet: Sheet?
    @State private var showingNotifications = false
    @State private var showingPersonal = false
    // Read here too, so the row's detail changes when a reminder is switched.
    @AppStorage(Reminder.checkIn.enabledKey) private var checkInOn = false
    @AppStorage(Reminder.streak.enabledKey) private var streakOn = false
    @AppStorage(Reminder.weekly.enabledKey) private var weeklyOn = false
    @State private var export: ExportFile?
    @State private var isExporting = false
    @State private var errorMessage: String?
    @State private var notice: String?
    @State private var isSendingLink = false
    @State private var isSigningOutOthers = false
    @State private var isRefreshing = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.section) {
                if let errorMessage {
                    ErrorNote(message: errorMessage)
                }
                if let notice {
                    Text(notice)
                        .nfFont(.body)
                        .foregroundStyle(.ink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .panel(padding: 16)
                        .accessibilityIdentifier("settingsNotice")
                        .transition(.nfArrive)
                }

                SettingsSection(title: "Account") {
                    SettingsRow(title: "Name and email", systemImage: "person",
                                detail: user.emailVerified ? user.email : "\(user.email), not confirmed") { sheet = .profile }
                    if !user.emailVerified {
                        RowDivider()
                        SettingsRow(title: "Send the confirmation link", systemImage: "envelope",
                                    detail: "So you can always reset your password",
                                    isWorking: isSendingLink) { resendLink() }
                            .accessibilityIdentifier("sendConfirmation")
                    }
                    RowDivider()
                    SettingsRow(title: user.hasPassword ? "Password" : "Add a password", systemImage: "key",
                                detail: nil) { sheet = .password }
                }

                SettingsSection(title: "Personal") {
                    SettingsRow(title: "You and your coach", systemImage: "person.crop.circle",
                                detail: "Body, goals, coaching style, what it remembers") { showingPersonal = true }
                }

                SettingsSection(title: "Appearance") {
                    appearanceSettings
                }

                SettingsSection(title: "Preferences") {
                    preferences
                }

                SettingsSection(title: "Notifications") {
                    SettingsRow(title: "Reminders", systemImage: "bell", detail: notificationsDetail) {
                        showingNotifications = true
                    }
                    .accessibilityIdentifier("notifications")
                }

                if AppleHealth.isAvailable {
                    SettingsSection(title: "Apple Health") {
                        appleHealth
                    }
                }

                SettingsSection(title: "Privacy and security") {
                    if AppLock.isAvailable {
                        SettingsToggle(title: "Lock with \(AppLock.methodName)",
                                       detail: nil,
                                       isOn: Binding(get: { lockOn }, set: { on in Task { _ = await lock.setEnabled(on) } }))
                            .accessibilityIdentifier("appLockToggle")
                        RowDivider()
                    }
                    if user.hasPassword {
                        SettingsRow(title: "Two-step sign-in", systemImage: "lock.shield",
                                    detail: user.twoFactor ? "On, a code by email" : "Off") { sheet = .twoStep }
                            .accessibilityIdentifier("twoStep")
                        RowDivider()
                    }
                    SettingsRow(title: "Sign out other devices", systemImage: "rectangle.portrait.and.arrow.right",
                                detail: "Other devices and the website",
                                isWorking: isSigningOutOthers) { signOutOthers() }
                        .accessibilityIdentifier("signOutOthers")
                }

                SettingsSection(title: "Your data") {
                    SettingsRow(title: "Download your data", systemImage: "square.and.arrow.down",
                                detail: nil, isWorking: isExporting) { download() }
                    RowDivider()
                    SettingsRow(title: "Reload from the server", systemImage: "arrow.clockwise",
                                detail: "If something here doesn’t match the website",
                                isWorking: isRefreshing) { reloadEverything() }
                        .accessibilityIdentifier("reloadData")
                    RowDivider()
                    SettingsRow(title: "Delete account", systemImage: "trash", detail: nil, isDestructive: true) {
                        sheet = .deleteAccount
                    }
                }

                SettingsSection(title: "About") {
                    LegalRow(document: .privacy)
                    RowDivider()
                    LegalRow(document: .terms)
                    RowDivider()
                    LinkRow(title: "Contact", url: AppConfig.productionURL.appending(path: "contact"))
                }

                Button("Sign out") { session.signOut() }
                    .buttonStyle(OutlineButtonStyle())

                Text("NutriFlow \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")")
                    .nfFont(.caption)
                    .foregroundStyle(.inkMuted)
                    .frame(maxWidth: .infinity)
            }
            .screenPadding()
            .errorFeedback(errorMessage)
            .animation(.nfBase, value: notice)
        }
        .themedBackground()
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .profile:
                ProfileSheet(user: user) { name, email in try await session.updateProfile(name: name, email: email); Toaster.shared.show("Profile saved") }
            case .password:
                PasswordSheet(hasPassword: user.hasPassword) { current, new in
                    try await session.changePassword(current: current, new: new)
                    Toaster.shared.show("Password changed", systemImage: "lock.fill")
                }
            case .deleteAccount:
                DeleteAccountSheet(hasPassword: user.hasPassword) { try await session.deleteAccount(password: $0) }
            case .twoStep:
                TwoStepSheet(user: user)
            }
        }
        .navigationDestination(isPresented: $showingPersonal) { PersonalView() }
        .navigationDestination(isPresented: $showingNotifications) { NotificationsView() }
        .sheet(item: $export) { file in
            ShareSheet(items: [file.url])
                .presentationDetents([.medium, .large])
        }
    }

    /// "Check-in, streak" or "Off".
    private var notificationsDetail: String {
        let on = [checkInOn ? "Check-in" : nil, streakOn ? "Streak" : nil, weeklyOn ? "Sundays" : nil].compactMap { $0 }
        return on.isEmpty ? "Off" : on.joined(separator: ", ")
    }

    /// How the app looks on this phone. None of it touches the account.
    private var appearanceSettings: some View {
        VStack(alignment: .leading, spacing: 0) {
            ChoiceBar(label: "Mode", options: Appearance.allCases,
                      selection: Binding(get: { Appearance(rawValue: appearance) ?? .system },
                                         set: { appearance = $0.rawValue }))
                .padding(.vertical, 16)
            RowDivider()
            ThemePicker(selection: $theme)
                .padding(.vertical, 16)
            RowDivider()
            ChoiceBar(label: "Text size", options: TextSize.allCases, selection: $textSize)
                .padding(.vertical, 16)
                .accessibilityIdentifier("textSize")
            RowDivider()
            ChoiceBar(label: "Cards", options: CardStyle.allCases, selection: $cardStyle)
                .padding(.vertical, 16)
            RowDivider()
            SettingsToggle(title: "Animations", detail: nil,
                           isOn: $animationsOn)
                .accessibilityIdentifier("animationsToggle")
            RowDivider()
            SettingsToggle(title: "Intro when the app opens", detail: nil,
                           isOn: $introOn)
                .accessibilityIdentifier("introToggle")
        }
    }

    /// How the app behaves on this phone. None of it touches the account.
    private var preferences: some View {
        VStack(alignment: .leading, spacing: 0) {
            ChoiceBar(label: "Open on", options: StartTab.allCases, selection: $startTab)
                .padding(.vertical, 16)
            RowDivider()
            ChoiceBar(label: "Calories on Today", options: TodayCalories.allCases, selection: $todayCalories,
                      title: { $0 == .eaten ? "Eaten of goal" : "Left today" })
                .padding(.vertical, 16)
            RowDivider()
            ChoiceBar(label: "Units", options: UnitSystem.allCases,
                      selection: Binding(get: { UnitSystem(rawValue: units) ?? .metric },
                                         set: { units = $0.rawValue }),
                      title: { $0 == .us ? "US (oz, lb)" : "Metric (g, kg)" })
                .padding(.vertical, 16)
            RowDivider()
            ChoiceBar(label: "Weeks start on", options: WeekStart.allCases, selection: $weekStart)
                .padding(.vertical, 16)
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
            RowDivider()
            SettingsToggle(title: "Haptics", detail: nil,
                           isOn: $hapticsOn)
                .accessibilityIdentifier("hapticsToggle")
        }
    }

    private var appleHealth: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsToggle(title: "Use Apple Health",
                           detail: "Sleep, heart rate and workouts from your watch.",
                           isOn: Binding(get: { healthOn }, set: { setHealth($0) }),
                           tint: Flow.recover.solid)
                .accessibilityIdentifier("healthToggle")
            if healthOn {
                Text("Read-only. Change access in the Health app.")
                    .nfFont(.caption)
                    .foregroundStyle(.inkMuted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 14)
                    .transition(.nfArrive)
            }
        }
        .animation(.nfBase, value: healthOn)
    }

    private func setHealth(_ on: Bool) {
        errorMessage = nil
        guard on else {
            healthOn = false
            return
        }
        Task {
            do {
                try await AppleHealth.shared.requestAccess()
                healthOn = true
                await today.importFromHealth()
            } catch {
                errorMessage = "Apple Health isn’t available right now. Try again in a moment."
            }
        }
    }

    private func resendLink() {
        guard !isSendingLink else { return }
        isSendingLink = true
        errorMessage = nil
        notice = nil
        Task {
            do {
                notice = try await session.resendVerification()
            } catch {
                errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
            }
            isSendingLink = false
        }
    }

    private func signOutOthers() {
        guard !isSigningOutOthers else { return }
        isSigningOutOthers = true
        errorMessage = nil
        notice = nil
        Task {
            do {
                try await session.signOutOtherDevices()
                notice = "Signed out everywhere else. You’re still signed in here."
                Toaster.shared.show("Signed out on other devices")
            } catch {
                errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
            }
            isSigningOutOthers = false
        }
    }

    /// Drops this phone's copy of the account's logs and plans, and loads them again.
    private func reloadEverything() {
        guard !isRefreshing else { return }
        isRefreshing = true
        errorMessage = nil
        notice = nil
        DiskCache.forAccount(user.id).clear()
        Task {
            async let logs: Void = today.load()
            async let plans: Void = library.load()
            async let account: Void = session.refreshUser()
            _ = await (logs, plans, account)
            notice = "Up to date."
            isRefreshing = false
        }
    }

    private func download() {
        guard !isExporting else { return }
        isExporting = true
        errorMessage = nil
        Task {
            do {
                let data = try await session.exportData()
                let url = FileManager.default.temporaryDirectory
                    .appending(path: "nutriflow-data-\(DayKey(.now)).json")
                try data.write(to: url, options: .atomic)
                export = ExportFile(url: url)
            } catch {
                errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
            }
            isExporting = false
        }
    }
}

private struct ExportFile: Identifiable {
    let url: URL
    var id: URL { url }
}

/// The privacy policy or terms, opened in the app.
private struct LegalRow: View {
    let document: LegalDocument

    var body: some View {
        NavigationLink { LegalView(document: document) } label: {
            HStack {
                Text(document.title)
                    .nfFont(.headline)
                    .foregroundStyle(.ink)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.inkMuted)
            }
            .padding(.vertical, 12)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("open-\(document.id)")
    }
}

private struct LinkRow: View {
    let title: String
    let url: URL

    var body: some View {
        Link(destination: url) {
            HStack {
                Text(title)
                    .nfFont(.headline)
                    .foregroundStyle(.ink)
                Spacer()
                Image(systemName: "arrow.up.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.inkMuted)
            }
            .padding(.vertical, 12)
            .contentShape(.rect)
        }
    }
}

/// The system share sheet, for saving or sending the data file.
private struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
