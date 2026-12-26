import Foundation

/// What Train leads with: today's session, said for today. From the coach's plan when it names
/// days (a session missed since the last workout moves to today), from today's check-in, or the
/// next day of your split. Once something is logged today, what's next.
struct TrainingToday: Equatable {
    enum State: Equatable {
        /// Trained today already.
        case done(name: String)
        /// A session to do today; `exercises` are the plan's, empty for a split day.
        case session(title: String, minutes: Int, exercises: [String])
        case rest
    }

    let state: State
    /// Where it came from, or why: "From your plan", "Moved from Tuesday", "Next in your split".
    let note: String
    /// After today: "Next: Saturday, legs", "Next: pull".
    let next: String?
    /// The plan it came from, to open.
    let planID: String?

    /// The app's copy is English; a calendar without a locale gives short names.
    private static let dayNames = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]

    static func make(workouts: [Workout], plan: SavedPlan?, dayPlan: DayPlan?, program: SplitProgram?,
                     weeklyGoal: Int, weekStart: WeekStart, now: Date = .now, calendar: Calendar = .current) -> TrainingToday {
        let today = DayKey(now, calendar: calendar)
        let firstDay = weekStart.start(of: today)
        let weekDays = Set((0..<7).map { firstDay.adding(days: $0, calendar: calendar) })
        let trainedDays = Set(workouts.map { DayKey($0.date, calendar: calendar) })
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: now) ?? now
        let splitNext = DayPlan.next(sore: [], history: workouts, program: program, now: tomorrow)
        let scheduled: [(item: PlanItem, weekday: Int)] = (plan?.items ?? []).compactMap { item in
            guard let day = item.weekday else { return nil }
            return (item, day)
        }
        let weekday = calendar.component(.weekday, from: now)

        /// The plan's next named day after today: "Saturday, legs".
        func nextScheduled() -> String? {
            var best: (gap: Int, entry: (item: PlanItem, weekday: Int))?
            for entry in scheduled {
                let gap: Int = (entry.weekday - weekday + 6) % 7
                if best == nil || gap < best!.gap { best = (gap, entry) }
            }
            guard let entry = best?.entry else { return nil }
            let name: String = Self.dayNames[entry.weekday - 1]
            return "\(name), \(entry.item.planTitle.lowercased())"
        }

        // Trained today: say so, and what comes next.
        if let done = workouts.filter({ DayKey($0.date, calendar: calendar) == today }).max(by: { $0.date < $1.date }) {
            let next = nextScheduled() ?? splitNext.map { $0.planTitle.lowercased() }
            return TrainingToday(state: .done(name: done.workoutName ?? done.type.rawValue), note: "Done today",
                                 next: next.map { "Next: \($0)" }, planID: plan?.id)
        }

        if let plan, !scheduled.isEmpty {
            // Today's own session in the plan.
            if let item = scheduled.first(where: { $0.weekday == weekday && !$0.item.isCompleted })?.item {
                return TrainingToday(state: .session(title: item.planTitle, minutes: item.minutes, exercises: item.exercises.map(\.name)),
                                     note: "From your plan", next: nil, planID: plan.id)
            }
            // One missed since the last workout this week (and since the plan was made) moves to today.
            let lastTrained = trainedDays.filter { $0 < today }.max()
            let planStart = DayKey(plan.generatedAt, calendar: calendar)
            let missed = scheduled.compactMap { entry -> (item: PlanItem, day: DayKey)? in
                let offset = (entry.weekday - calendar.component(.weekday, from: firstDay.startDate(calendar: calendar)) + 7) % 7
                let day = firstDay.adding(days: offset, calendar: calendar)
                guard day < today, day >= planStart, !entry.item.isCompleted, !trainedDays.contains(day) else { return nil }
                if let lastTrained, day <= lastTrained { return nil }
                return (entry.item, day)
            }.min { $0.day < $1.day }
            if let missed {
                let name = Self.dayNames[calendar.component(.weekday, from: missed.day.startDate(calendar: calendar)) - 1]
                return TrainingToday(state: .session(title: missed.item.planTitle, minutes: missed.item.minutes,
                                                     exercises: missed.item.exercises.map(\.name)),
                                     note: "Moved from \(name)", next: nil, planID: plan.id)
            }
            return TrainingToday(state: .rest, note: "A rest day in your plan",
                                 next: nextScheduled().map { "Next: \($0)" }, planID: plan.id)
        }

        // A plan without days: its next session.
        if let plan, let item = plan.items.first(where: { !$0.isCompleted }) {
            return TrainingToday(state: .session(title: item.planTitle, minutes: item.minutes, exercises: item.exercises.map(\.name)),
                                 note: "Next in your plan", next: nil, planID: plan.id)
        }

        // Checked in: the session the check-in made.
        if let dayPlan {
            if dayPlan.isRest {
                return TrainingToday(state: .rest, note: "Rest, from your check-in",
                                     next: splitNext.map { "Next: \($0.planTitle.lowercased())" }, planID: nil)
            }
            return TrainingToday(state: .session(title: dayPlan.focus?.planTitle ?? "Mobility", minutes: dayPlan.minutes, exercises: []),
                                 note: "From your check-in", next: nil, planID: nil)
        }

        // The week's goal is in: rest is fair, the next day is there if wanted.
        let reached = weeklyGoal > 0 && trainedDays.intersection(weekDays).count >= weeklyGoal
        if reached {
            return TrainingToday(state: .rest, note: "Your goal for the week is in",
                                 next: splitNext.map { "Next: \($0.planTitle.lowercased())" }, planID: nil)
        }
        let day = DayPlan.next(sore: [], history: workouts, program: program, now: now) ?? .fullBody
        return TrainingToday(state: .session(title: day.planTitle, minutes: 45, exercises: []),
                             note: program != nil ? "Next in your split" : "Not what you trained last time",
                             next: nil, planID: nil)
    }
}

extension PlanItem {
    /// The weekday a session is for (1 is Sunday, as `Calendar` counts), from a day field or a
    /// day named in its title: "Tuesday: HIIT", "Tue - Legs".
    var weekday: Int? {
        let text = (fields["day"]?.string ?? title).lowercased()
        let words = text.split(whereSeparator: { !$0.isLetter }).map(String.init)
        let names = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]
        for word in words {
            if let index = names.firstIndex(where: { $0 == word || (word.count >= 3 && $0.hasPrefix(word) && word.count <= 4) }) {
                return index + 1
            }
        }
        return nil
    }

    /// The title without its day: "Tuesday: HIIT" is "HIIT".
    var planTitle: String {
        guard weekday != nil else { return title }
        let names = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday",
                     "sun", "mon", "tue", "tues", "wed", "thu", "thur", "thurs", "fri", "sat"]
        let pattern = "^\\s*(day\\s*\\d+\\s*)?(\(names.joined(separator: "|")))\\b[\\s:,.\\-–—()]*"
        let cleaned = title.replacingOccurrences(of: pattern, with: "", options: [.regularExpression, .caseInsensitive])
            .trimmingCharacters(in: .whitespaces)
        return cleaned.isEmpty ? title : cleaned
    }
}
