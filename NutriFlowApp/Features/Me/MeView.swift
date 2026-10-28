import SwiftUI

/// Me: the account, its goals, how the app behaves on this phone, and your data.
struct MeView: View {
    enum Sheet: String, Identifiable {
        case targets, training, about, profile, password, deleteAccount
        var id: String { rawValue }
    }

    @Environment(SessionStore.self) private var session
    @Environment(TodayStore.self) private var today
    let user: User

    @AppStorage(Appearance.storageKey) private var appearance = Appearance.system.rawValue
    @AppStorage(UnitSystem.storageKey) private var units = UnitSystem.current.rawValue
    @AppStorage(CheckInReminder.enabledKey) private var reminderOn = false
    @AppStorage(CheckInReminder.minutesKey) private var reminderMinutes = CheckInReminder.defaultMinutes
    @AppStorage(AppleHealth.connectedKey) private var healthOn = false

    @State private var sheet: Sheet?
    @State private var showingMemory = false
    @State private var export: ExportFile?
    @State private var isExporting = false
    @State private var errorMessage: String?
    @State private var savedCount = 0

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(user.username)
                            .font(.nfDisplay)
                            .foregroundStyle(.ink)
                            .lineLimit(2)
                            .minimumScaleFactor(0.7)
                            .accessibilityAddTraits(.isHeader)
                        Text(user.email)
                            .font(.nfBody)
                            .foregroundStyle(.inkMuted)
                    }

                    if let errorMessage {
                        ErrorNote(message: errorMessage)
                    }

                    SettingsSection(title: "Goals") {
                        let targets = FuelTargets(goals: user.goals)
                        SettingsRow(title: "Fuel targets", systemImage: "fork.knife",
                                    detail: "\(targets.calories.formatted()) kcal, \(targets.protein) g protein") { sheet = .targets }
                        RowDivider()
                        SettingsRow(title: "Training goal", systemImage: "figure.run",
                                    detail: "\(user.goals.weeklyWorkouts) sessions a week") { sheet = .training }
                    }

                    SettingsSection(title: "Your coach") {
                        SettingsRow(title: "About you", systemImage: "person.text.rectangle",
                                    detail: aboutDetail) { sheet = .about }
                        RowDivider()
                        SettingsRow(title: "What your coach remembers", systemImage: "bookmark",
                                    detail: "From your chats. Remove anything.") { showingMemory = true }
                    }

                    SettingsSection(title: "Account") {
                        SettingsRow(title: "Name and email", systemImage: "person", detail: nil) { sheet = .profile }
                        RowDivider()
                        SettingsRow(title: "Password", systemImage: "key", detail: nil) { sheet = .password }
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
                                      title: { $0 == .us ? "US (oz, fl oz)" : "Metric (g, ml)" })
                                .padding(.vertical, 12)
                            RowDivider()
                            reminder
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
                .padding(.horizontal, 20)
                .padding(.bottom, 32)
                .errorFeedback(errorMessage)
            }
            .background(.canvas)
            .sheet(item: $sheet) { sheet in
                switch sheet {
                case .targets:
                    TargetsSheet(goals: user.goals) { try await today.updateGoals($0); savedCount += 1 }
                case .training:
                    GoalsSheet(goals: user.goals) { try await today.updateGoals($0); savedCount += 1 }
                case .about:
                    AboutSheet(about: user.about) { try await session.updateAbout($0); savedCount += 1 }
                case .profile:
                    ProfileSheet(user: user) { name, email in try await session.updateProfile(name: name, email: email); savedCount += 1 }
                case .password:
                    PasswordSheet { current, new in try await session.changePassword(current: current, new: new); savedCount += 1 }
                case .deleteAccount:
                    DeleteAccountSheet { try await session.deleteAccount(password: $0) }
                }
            }
            .navigationDestination(isPresented: $showingMemory) { CoachMemoryView() }
            .sheet(item: $export) { file in
                ShareSheet(items: [file.url])
                    .presentationDetents([.medium, .large])
            }
        }
        .sensoryFeedback(.success, trigger: savedCount)
    }

    /// "Build muscle, vegetarian", or a nudge when it is empty.
    private var aboutDetail: String {
        let about = user.about
        let parts = [about.goal] + about.diet.map { $0.lowercased() }
        let summary = parts.compactMap { $0 }.joined(separator: ", ")
        return summary.isEmpty ? (about.isEmpty ? "Your goal, diet and injuries" : "Saved") : summary
    }

    private var reminder: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(isOn: Binding(get: { reminderOn }, set: { setReminder($0) })) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Morning check-in reminder")
                        .font(.nfHeadline)
                        .foregroundStyle(.ink)
                    Text("One nudge a day, so the verdict is ready when you are.")
                        .font(.nfCaption)
                        .foregroundStyle(.inkMuted)
                }
            }
            .tint(Flow.recover.solid)
            if reminderOn {
                DatePicker("Time", selection: reminderTime, displayedComponents: .hourAndMinute)
                    .font(.nfLabel)
                    .tint(.ink)
                    .transition(.nfArrive)
            }
        }
        .padding(.vertical, 12)
        .animation(.nfBase, value: reminderOn)
    }

    private var appleHealth: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(isOn: Binding(get: { healthOn }, set: { setHealth($0) })) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Use Apple Health")
                        .font(.nfHeadline)
                        .foregroundStyle(.ink)
                    Text("Your watch’s sleep and heart rate fill in the check-in and move the verdict, and so today’s carbs. Workouts it records log themselves.")
                        .font(.nfCaption)
                        .foregroundStyle(.inkMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .tint(Flow.recover.solid)
            .accessibilityIdentifier("healthToggle")
            if healthOn {
                Text("Choose what NutriFlow can read in the Health app, under Sharing. NutriFlow only reads; it never writes to Health.")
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

    private var reminderTime: Binding<Date> {
        Binding {
            Calendar.current.date(from: DateComponents(hour: reminderMinutes / 60, minute: reminderMinutes % 60)) ?? .now
        } set: { date in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
            reminderMinutes = (parts.hour ?? 7) * 60 + (parts.minute ?? 30)
            Task { _ = await CheckInReminder.schedule(atMinutes: reminderMinutes) }
        }
    }

    private func setReminder(_ on: Bool) {
        errorMessage = nil
        guard on else {
            reminderOn = false
            CheckInReminder.cancel()
            return
        }
        Task {
            if await CheckInReminder.schedule(atMinutes: reminderMinutes) {
                reminderOn = true
            } else {
                errorMessage = "Notifications are off for NutriFlow. Turn them on in Settings to get the reminder."
            }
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

/// A titled group of settings in a panel. Rows are separated with `RowDivider`.
struct SettingsSection<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.nfLabel)
                .foregroundStyle(.inkMuted)
            VStack(alignment: .leading, spacing: 0) {
                content
            }
            .padding(.horizontal, 16)
            .background(.surface, in: .rect(cornerRadius: Radius.panel))
            .overlay(RoundedRectangle(cornerRadius: Radius.panel).strokeBorder(.border))
        }
    }
}

struct RowDivider: View {
    var body: some View { Divider().overlay(Color.border) }
}

/// A setting that opens something: an icon, a title, what it's set to, and a chevron.
struct SettingsRow: View {
    let title: String
    let systemImage: String
    let detail: String?
    var isDestructive = false
    var isWorking = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: systemImage)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(isDestructive ? Color.danger : Color.ink)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.nfHeadline)
                        .foregroundStyle(isDestructive ? Color.danger : Color.ink)
                    if let detail {
                        Text(detail)
                            .font(.nfCaption)
                            .foregroundStyle(.inkMuted)
                    }
                }
                Spacer()
                if isWorking {
                    ProgressView()
                } else {
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.inkMuted)
                }
            }
            .padding(.vertical, 12)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityHint(detail ?? "")
    }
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
