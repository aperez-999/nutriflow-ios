import SwiftUI

/// Today. For now: the greeting and the account's goals; the verdict and logging come next.
struct TodayView: View {
    @Environment(SessionStore.self) private var store
    let user: User

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(Date.now, format: .dateTime.weekday(.wide).month(.wide).day())
                            .font(.nfLabel)
                            .foregroundStyle(.inkMuted)
                        Text("\(Greeting.forHour(Calendar.current.component(.hour, from: .now))), \(user.username).")
                            .font(.nfDisplay)
                            .foregroundStyle(.ink)
                            .accessibilityAddTraits(.isHeader)
                    }

                    VStack(alignment: .leading, spacing: 14) {
                        Text("Your goals")
                            .font(.nfHeadline)
                            .foregroundStyle(.ink)
                        HStack(alignment: .top, spacing: 12) {
                            GoalFigure(flow: .fuel, value: user.goals.dailyCalories, unit: "calories a day")
                            GoalFigure(flow: .fuel, value: user.goals.dailyProtein, unit: "g protein a day")
                            GoalFigure(flow: .train, value: user.goals.weeklyWorkouts, unit: "sessions a week")
                        }
                    }
                    .panel()
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
            }
            .background(.canvas)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu("Account", systemImage: "person.crop.circle") {
                        Text(user.email)
                        Button("Sign out", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) {
                            store.signOut()
                        }
                    }
                    .tint(.ink)
                }
            }
        }
    }
}

private struct GoalFigure: View {
    let flow: Flow
    let value: Int
    let unit: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            FillBar(fraction: 1, color: flow.solid, height: 4)
                .frame(width: 24)
            CountingNumber(value: value)
                .foregroundStyle(.ink)
                .minimumScaleFactor(0.7)
                .lineLimit(1)
            Text(unit)
                .font(.nfCaption)
                .foregroundStyle(.inkMuted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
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
