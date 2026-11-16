import SwiftUI

/// Settings, behind the gear in Me: the account, how the app looks and behaves on this phone,
/// reminders, Apple Health, privacy and security, your data, and the legal pages. Me keeps what is about you.
struct SettingsView: View {
    enum Sheet: String, Identifiable {
        case profile, password, deleteAccount
        var id: String { rawValue }
    }

    @Environment(SessionStore.self) private var session
    @Environment(TodayStore.self) private var today
    @Environment(AppLock.self) private var lock
    let user: User

    @AppStorage(Appearance.storageKey) private var appearance = Appearance.system.rawValue
    @AppStorage(UnitSystem.storageKey) private var units = UnitSystem.current.rawValue
    @AppStorage(AppleHealth.connectedKey) private var healthOn = false
    @AppStorage(AppLock.enabledKey) private var lockOn = false
    @AppStorage(TextSize.storageKey) private var textSize = TextSize.standard
    @AppStorage(WeekStart.storageKey) private var weekStart = WeekStart.monday
    @AppStorage(Haptics.storageKey) private var hapticsOn = true
    @AppStorage(CardStyle.storageKey) private var cardStyle = CardStyle.soft
    @AppStorage(StartTab.storageKey) private var startTab = StartTab.today
    @AppStorage(TodayCalories.storageKey) private var todayCalories = TodayCalories.eaten
    @AppStorage(Motion.animationsKey) private var animationsOn = true
    @AppStorage(Motion.introKey) private var introOn = true

    @State private var sheet: Sheet?
    @State private var showingNotifications = false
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
    @State private var savedCount = 0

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
                                    detail: "Confirming your email means you can always reset your password",
                                    isWorking: isSendingLink) { resendLink() }
                            .accessibilityIdentifier("sendConfirmation")
                    }
                    RowDivider()
                    SettingsRow(title: user.hasPassword ? "Password" : "Add a password", systemImage: "key",
                                detail: user.google ? "You can also sign in with Google" : nil) { sheet = .password }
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
                                       detail: "NutriFlow asks for it each time you come back to the app.",
                                       isOn: Binding(get: { lockOn }, set: { on in Task { _ = await lock.setEnabled(on) } }))
                            .accessibilityIdentifier("appLockToggle")
                        RowDivider()
                    }
                    SettingsRow(title: "Sign out other devices", systemImage: "rectangle.portrait.and.arrow.right",
                                detail: "Everywhere else you’re signed in, the website included",
                                isWorking: isSigningOutOthers) { signOutOthers() }
                        .accessibilityIdentifier("signOutOthers")
                }

                SettingsSection(title: "Your data") {
                    SettingsRow(title: "Download your data", systemImage: "square.and.arrow.down",
                                detail: "Everything on your account, as one file", isWorking: isExporting) { download() }
                    RowDivider()
                    SettingsRow(title: "Delete account", systemImage: "trash", detail: nil, isDestructive: true) {
                        sheet = .deleteAccount
                    }
                }

                SettingsSection(title: "About") {
                    LinkRow(title: "Privacy policy", url: AppConfig.productionURL.appending(path: "privacy"))
                    RowDivider()
                    LinkRow(title: "Terms of use", url: AppConfig.productionURL.appending(path: "terms"))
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
        .background(.canvas)
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .profile:
                ProfileSheet(user: user) { name, email in try await session.updateProfile(name: name, email: email); savedCount += 1 }
            case .password:
                PasswordSheet(hasPassword: user.hasPassword) { current, new in
                    try await session.changePassword(current: current, new: new)
                    savedCount += 1
                }
            case .deleteAccount:
                DeleteAccountSheet(hasPassword: user.hasPassword) { try await session.deleteAccount(password: $0) }
            }
        }
        .navigationDestination(isPresented: $showingNotifications) { NotificationsView() }
        .sheet(item: $export) { file in
            ShareSheet(items: [file.url])
                .presentationDetents([.medium, .large])
        }
        .haptic(.success, trigger: savedCount)
    }

    /// "Check-in, streak" or "Off".
    private var notificationsDetail: String {
        let on = [checkInOn ? "Check-in" : nil, streakOn ? "Streak" : nil, weeklyOn ? "Sundays" : nil].compactMap { $0 }
        return on.isEmpty ? "Off" : on.joined(separator: ", ")
    }

    /// How the app looks on this phone. None of it touches the account.
    private var appearanceSettings: some View {
        VStack(alignment: .leading, spacing: 0) {
            ChoiceBar(label: "Theme", options: Appearance.allCases,
                      selection: Binding(get: { Appearance(rawValue: appearance) ?? .system },
                                         set: { appearance = $0.rawValue }))
                .padding(.vertical, 16)
            RowDivider()
            ChoiceBar(label: "Text size", options: TextSize.allCases, selection: $textSize)
                .padding(.vertical, 16)
                .accessibilityIdentifier("textSize")
            RowDivider()
            ChoiceBar(label: "Cards", options: CardStyle.allCases, selection: $cardStyle)
                .padding(.vertical, 16)
            RowDivider()
            SettingsToggle(title: "Animations", detail: "Rings drawing, numbers counting up, cards sliding in.",
                           isOn: $animationsOn)
                .accessibilityIdentifier("animationsToggle")
            RowDivider()
            SettingsToggle(title: "Intro when the app opens", detail: "The short bars and logo at launch.",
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
            SettingsToggle(title: "Haptics", detail: "A light tap when you save, choose or switch tabs.",
                           isOn: $hapticsOn)
                .accessibilityIdentifier("hapticsToggle")
        }
    }

    private var appleHealth: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsToggle(title: "Use Apple Health",
                           detail: "Sleep and heart rate move your verdict; watch workouts log themselves.",
                           isOn: Binding(get: { healthOn }, set: { setHealth($0) }),
                           tint: Flow.recover.solid)
                .accessibilityIdentifier("healthToggle")
            if healthOn {
                Text("NutriFlow only reads. Change what it can read in the Health app, under Sharing.")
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
                savedCount += 1
            } catch {
                errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
            }
            isSigningOutOthers = false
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
