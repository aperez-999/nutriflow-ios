import SwiftUI

/// Everything about them in one place: their body, what they train for, how the coach should
/// coach them, and what it remembers. Reached from Profile and from Settings.
struct PersonalView: View {
    enum Sheet: String, Identifiable {
        case body, about, style
        var id: String { rawValue }
    }

    @Environment(SessionStore.self) private var session
    @Environment(TodayStore.self) private var today
    @State private var sheet: Sheet?
    @State private var showingMemory = false

    var body: some View {
        ScrollView {
            if let user = session.user {
                VStack(alignment: .leading, spacing: Space.section) {
                    SettingsSection(title: "You") {
                        SettingsRow(title: "Your body", systemImage: "ruler", detail: Self.bodyDetail(user.body)) { sheet = .body }
                        RowDivider()
                        SettingsRow(title: "About you", systemImage: "person.text.rectangle",
                                    detail: Self.aboutDetail(user.about)) { sheet = .about }
                    }
                    SettingsSection(title: "Your coach") {
                        SettingsRow(title: "Coaching style", systemImage: "slider.horizontal.3",
                                    detail: user.coachStyle.summary ?? "How it talks to you and trains you") { sheet = .style }
                            .accessibilityIdentifier("coachStyleSetting")
                        RowDivider()
                        SettingsRow(title: "What your coach remembers", systemImage: "bookmark",
                                    detail: "From your chats. Remove anything.") { showingMemory = true }
                    }
                }
                .screenPadding()
                .sheet(item: $sheet) { sheet in content(sheet, user: user) }
            }
        }
        .themedBackground()
        .navigationTitle("Personal")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(isPresented: $showingMemory) { CoachMemoryView() }
    }

    @ViewBuilder private func content(_ sheet: Sheet, user: User) -> some View {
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
        }
    }

    /// "178 cm, 76 kg" (or feet and pounds), or what it's for when empty.
    static func bodyDetail(_ body: User.Body) -> String {
        guard let height = body.heightCm, let weight = body.weightKg else { return "Height and weight, for suggested targets" }
        if UnitSystem.current == .us {
            let inches = Int((height / 2.54).rounded())
            return "\(inches / 12) ft \(inches % 12) in, \(Int((weight * 2.20462).rounded())) lb"
        }
        return "\(Int(height.rounded())) cm, \(Int(weight.rounded())) kg"
    }

    /// "Build muscle, vegetarian", or what it's for when empty.
    static func aboutDetail(_ about: User.About) -> String {
        let summary = ([about.goal] + about.diet.map { $0.lowercased() }).compactMap { $0 }.joined(separator: ", ")
        return summary.isEmpty ? (about.isEmpty ? "Your goal, diet and injuries" : "Saved") : summary
    }
}
