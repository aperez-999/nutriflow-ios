import Foundation

/// One day's weight, in kilograms (shown in pounds when the user uses US units).
struct WeighIn: Codable, Equatable, Identifiable {
    var dayKey: DayKey
    var kg: Double
    var source: String?

    var id: DayKey { dayKey }
}

/// The weekly check-in, worked out on the server from food and weight (see the website's
/// backend/utils/energyBalance.js): the weight trend, what the user burns, and the calories
/// for their goal. Until there is enough data it says what it is waiting for.
struct EnergyBalance: Decodable, Equatable {
    struct Progress: Decodable, Equatable {
        struct Needs: Decodable, Equatable {
            let weighIns: Int
            let foodDays: Int
        }
        let weighIns: Int
        let foodDays: Int
        let needs: Needs
    }

    struct Suggestion: Decodable, Equatable {
        let calories: Int
        let weeklyRateKg: Double
        /// False when it is within 100 kcal of the current target.
        let differs: Bool
    }

    let status: String
    let progress: Progress
    let trendKg: Double?
    let weeklyChangeKg: Double?
    let expenditure: Int?
    let suggestion: Suggestion?
    /// "You burn about 2,550 kcal a day. To lose 0.5 kg a week, eat about 2,000 kcal."
    let line: String

    var isReady: Bool { status == "ready" }
}

/// Kilograms and pounds, as the user reads them: to a tenth, the way a scale does.
enum WeightUnit {
    static let poundsPerKilogram = 2.20462

    /// Where a body weight starts before there is one: a whole number in either unit.
    static var starting: Double { UnitSystem.current == .us ? kilograms(from: 154, system: .us) : 70 }

    /// As it's saved. A hundredth of a kilogram, because a tenth is 0.2 lb and 154.7 would come
    /// back as 154.8.
    static func saved(_ kg: Double) -> Double { (kg * 100).rounded() / 100 }

    static func display(_ kg: Double, system: UnitSystem = .current) -> String {
        system == .us ? "\((kg * poundsPerKilogram).fieldText) lb" : "\(kg.fieldText) kg"
    }

    /// "−0.5 kg a week" or "−1.1 lb a week"; "steady" near zero.
    static func weeklyChange(_ kg: Double, system: UnitSystem = .current) -> String {
        let value = system == .us ? kg * poundsPerKilogram : kg
        guard abs(value) >= 0.1 else { return "steady" }
        let sign = value > 0 ? "+" : "−"
        return "\(sign)\(abs(value).fieldText) \(system == .us ? "lb" : "kg") a week"
    }

    /// What was typed, as kilograms.
    static func kilograms(from typed: Double, system: UnitSystem = .current) -> Double {
        saved(system == .us ? typed / poundsPerKilogram : typed)
    }

    static func typed(fromKilograms kg: Double, system: UnitSystem = .current) -> Double {
        ((system == .us ? kg * poundsPerKilogram : kg) * 10).rounded() / 10
    }
}
