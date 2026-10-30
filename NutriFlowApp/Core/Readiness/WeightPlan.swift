import Foundation

/// Where weight is heading and what to do about it: the direction the person wants (from a goal
/// weight, or what they're training for), how the trend compares, when they'd get there at this
/// pace, and one or two pieces of advice that change with the numbers.
struct WeightPlan: Equatable {
    enum Direction: Equatable { case lose, gain, hold }

    enum Status: Equatable {
        /// Not enough weigh-ins yet to say.
        case learning
        case onTrack
        /// Moving the right way, faster than is good for keeping muscle (or putting on little fat).
        case tooFast
        /// Not moving the way they want.
        case offTrack
    }

    let direction: Direction
    let status: Status
    /// The day the trend would reach the goal weight at this pace, if it is heading there.
    let arrival: Date?
    let headline: String
    let advice: [String]

    /// About 7,700 kcal in a kilogram; a brisk walk burns about 5 kcal a minute.
    private static let kcalPerKg = 7700.0
    private static let walkKcalPerMinute = 5.0

    init(energy: EnergyBalance?, goalKg: Double?, aboutGoal: String?, currentTarget: Int, now: Date = .now,
         system: UnitSystem = .current) {
        let trend = energy?.trendKg
        let direction: Direction = if let goalKg, let trend, abs(goalKg - trend) >= 0.5 {
            goalKg < trend ? .lose : .gain
        } else if aboutGoal == "Lose fat" {
            .lose
        } else if aboutGoal == "Build muscle" {
            .gain
        } else {
            .hold
        }
        self.direction = direction

        guard let energy, energy.isReady, let trend, let change = energy.weeklyChangeKg else {
            status = .learning
            arrival = nil
            headline = "Still learning your trend."
            advice = ["Weigh in three or more mornings a week, before breakfast. About two weeks in, this shows where you’re heading and what to change."]
            return
        }

        let gap = Self.gap(direction: direction, change: change, trend: trend)
        // Losing more than 1% of body weight a week costs muscle; gaining over 0.5% is mostly fat.
        let tooFastLimit = direction == .lose ? trend * 0.01 : trend * 0.005
        let status: Status = switch direction {
        case .lose: change >= -0.1 ? .offTrack : (-change > tooFastLimit ? .tooFast : .onTrack)
        case .gain: change <= 0.05 ? .offTrack : (change > tooFastLimit ? .tooFast : .onTrack)
        case .hold: abs(change) <= 0.25 ? .onTrack : .offTrack
        }
        self.status = status

        if let goalKg, direction != .hold, status != .offTrack, change != 0 {
            let weeks = (goalKg - trend) / change
            arrival = weeks > 0 ? Calendar.current.date(byAdding: .day, value: Int((weeks * 7).rounded()), to: now) : nil
        } else {
            arrival = nil
        }

        let pace = WeightUnit.weeklyChange(change, system: system)
        let suggestion = energy.suggestion?.calories ?? currentTarget
        let fix = abs(Double(currentTarget - suggestion))
        let walk = Int((max(fix, 150) / Self.walkKcalPerMinute / 5).rounded()) * 5

        switch (direction, status) {
        case (_, .onTrack):
            headline = direction == .hold ? "Holding steady." : "On track, \(pace)."
            var lines = ["Keep doing what you’re doing. Your verdict still moves the carbs day to day."]
            if let arrival { lines.insert("At this pace you reach your goal around \(arrival.formatted(.dateTime.month(.wide).day())).", at: 0) }
            advice = lines
        case (.lose, .tooFast):
            headline = "Losing fast, \(pace)."
            advice = ["Eat about \(Int(gap * Self.kcalPerKg / 7 / 50) * 50) kcal more a day so the weight you lose is fat, not muscle.",
                      "Keep protein high and keep lifting."]
        case (.gain, .tooFast):
            headline = "Gaining fast, \(pace)."
            advice = ["Eat about \(Int(gap * Self.kcalPerKg / 7 / 50) * 50) kcal less a day; past this pace most of it is fat."]
        case (.lose, _):
            headline = change > 0.1 ? "Going up, \(pace)." : "Not losing yet."
            advice = ["Eat about \(suggestion.formatted()) kcal a day\(fix >= 100 ? " (\(Int(fix).formatted()) less than now)" : "").",
                      "Or add about \(walk) minutes of brisk walking a day. Small, steady changes stick."]
        case (.gain, _):
            headline = change < -0.1 ? "Going down, \(pace)." : "Not gaining yet."
            advice = ["Eat about \(suggestion.formatted()) kcal a day\(fix >= 100 ? ", \(Int(fix).formatted()) more than now" : "").",
                      "Most of it from carbs around training, and keep protein high."]
        case (.hold, _):
            headline = change > 0 ? "Drifting up, \(pace)." : "Drifting down, \(pace)."
            advice = ["To hold, eat about \(suggestion.formatted()) kcal a day."]
        }
    }

    /// How far the weekly change is from a healthy pace, in kg a week (positive means "too fast").
    private static func gap(direction: Direction, change: Double, trend: Double) -> Double {
        switch direction {
        case .lose: max(-change - trend * 0.0075, 0.1)
        case .gain: max(change - trend * 0.0035, 0.1)
        case .hold: abs(change)
        }
    }
}
