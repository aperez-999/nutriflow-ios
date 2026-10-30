import SwiftUI

/// Settings, behind the gear in Me: the account, Apple Health, how the app behaves on this
/// phone, your data, and the legal pages. Me keeps what is about you.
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
                        .font(.nfBody)
                        .foregroundStyle(.ink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .panel(padding: 12)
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

                SettingsSection(title: "Security") {
                    if AppLock.isAvailable {
                        Toggle(isOn: Binding(get: { lockOn }, set: { on in Task { _ = await lock.setEnabled(on) } })) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Lock with \(AppLock.methodName)")
                                    .font(.nfHeadline)
                                    .foregroundStyle(.ink)
                                Text("NutriFlow asks for it each time you come back to the app.")
                                    .font(.nfCaption)
                                    .foregroundStyle(.inkMuted)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .tint(Flow.fuel.solid)
                        .padding(.vertical, 12)
                        .accessibilityIdentifier("appLockToggle")
                        RowDivider()
                    }
                    SettingsRow(title: "Sign out other devices", systemImage: "rectangle.portrait.and.arrow.right",
                                detail: "Everywhere else you’re signed in, the website included",
                                isWorking: isSigningOutOthers) { signOutOthers() }
                        .accessibilityIdentifier("signOutOthers")
                }

                if AppleHealth.isAvailable {
                    SettingsSection(title: "Apple Health") {
                        appleHealth
                    }
                }

                SettingsSection(title: "On this phone") {
                    VStack(alignment: .leading, spacing: 0) {
                        ChoiceBar(label: "Appearance", options: Appearance.allCases,
                                  selection: Binding(get: { Appearance(rawValue: appearance) ?? .system },
                                                     set: { appearance = $0.rawValue }))
                            .padding(.vertical, 12)
                        RowDivider()
                        ChoiceBar(label: "Units", options: UnitSystem.allCases,
                                  selection: Binding(get: { UnitSystem(rawValue: units) ?? .metric },
                                                     set: { units = $0.rawValue }),
                                  title: { $0 == .us ? "US (oz, lb)" : "Metric (g, kg)" })
                            .padding(.vertical, 12)
                        RowDivider()
                        SettingsRow(title: "Notifications", systemImage: "bell", detail: notificationsDetail) {
                            showingNotifications = true
                        }
                        .accessibilityIdentifier("notifications")
                    }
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
                    .font(.nfCaption)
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
        .sensoryFeedback(.success, trigger: savedCount)
    }

    /// "Check-in, streak" or "Off".
    private var notificationsDetail: String {
        let on = [checkInOn ? "Check-in" : nil, streakOn ? "Streak" : nil, weeklyOn ? "Sundays" : nil].compactMap { $0 }
        return on.isEmpty ? "Off" : on.joined(separator: ", ")
    }

    private var appleHealth: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(isOn: Binding(get: { healthOn }, set: { setHealth($0) })) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Use Apple Health")
                        .font(.nfHeadline)
                        .foregroundStyle(.ink)
                    Text("Sleep and heart rate move your verdict; watch workouts log themselves.")
                        .font(.nfCaption)
                        .foregroundStyle(.inkMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .tint(Flow.recover.solid)
            .accessibilityIdentifier("healthToggle")
            if healthOn {
                Text("NutriFlow only reads. Change what it can read in the Health app, under Sharing.")
                    .font(.nfCaption)
                    .foregroundStyle(.inkMuted)
                    .fixedSize(horizontal: false, vertical: true)
                    .transition(.nfArrive)
            }
        }
        .padding(.vertical, 12)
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
                    .font(.nfHeadline)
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
