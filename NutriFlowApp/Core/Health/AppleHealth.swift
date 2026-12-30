import Foundation
import HealthKit

/// Where the app reads the body's numbers from. Apple Health on a phone; a fixed answer in tests.
protocol HealthReading {
    func signals(now: Date) async -> HealthSignals
    /// Workouts recorded since the last import (the anchor says where that was), and the
    /// anchor to pass next time.
    func newWorkouts(after anchor: Data?) async throws -> (workouts: [HealthWorkout], anchor: Data?)
    /// A workout a watch recorded over the same time, so a session logged here takes its
    /// calories and isn't imported again as a second workout.
    func workout(during interval: DateInterval) async -> HealthWorkout?
}

extension HealthReading {
    func workout(during interval: DateInterval) async -> HealthWorkout? { nil }
}

/// A workout recorded in Apple Health, by a watch or another app.
struct HealthWorkout: Equatable {
    let id: UUID
    let activity: HKWorkoutActivityType
    let start: Date
    let duration: TimeInterval
    let activeCalories: Double?

    var externalId: String { "apple-health:\(id.uuidString)" }

    /// As a NutriFlow session: the kind and name from the activity, effort from calories a minute.
    var newWorkout: NewWorkout {
        let minutes = (duration / 60).rounded()
        let perMinute = (activeCalories ?? 0) / max(minutes, 1)
        let intensity: Workout.Intensity = switch perMinute {
        case 10...: .high
        case 6..<10: .medium
        case _ where activeCalories == nil: .medium
        default: .low
        }
        return NewWorkout(date: start, type: activity.kind, workoutName: activity.name, duration: minutes,
                          caloriesBurned: (activeCalories ?? 0).rounded(), intensity: intensity, externalId: externalId)
    }
}

/// Apple Health on this phone. Reads only; NutriFlow writes nothing to Health.
final class AppleHealth: HealthReading {
    static let shared = AppleHealth()
    /// The user turned Apple Health on in Settings. Kept on this phone, like Health itself.
    static let connectedKey = "health.connected"

    static var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    private let store = HKHealthStore()
    private var isConnected: Bool { UserDefaults.standard.bool(forKey: Self.connectedKey) }

    static let readTypes: Set<HKObjectType> = [
        HKCategoryType(.sleepAnalysis),
        HKQuantityType(.heartRateVariabilitySDNN),
        HKQuantityType(.restingHeartRate),
        HKQuantityType(.activeEnergyBurned),
        HKQuantityType(.bodyMass),
        HKObjectType.workoutType(),
    ]

    /// The Health app, where access is changed once Apple's sheet has been answered.
    static let appURL = URL(string: "x-apple-health://")!

    /// False once Apple's sheet has been answered on this phone: iOS shows it only once, and
    /// after that NutriFlow's access is changed in the Health app.
    func willAsk() async -> Bool {
        (try? await store.statusForAuthorizationRequest(toShare: [], read: Self.readTypes)) == .shouldRequest
    }

    /// Shows Apple's permission sheet the first time. Health never says which types the user
    /// allowed (HealthKit doesn't say what was refused); anything refused just reads as empty.
    func requestAccess() async throws {
        #if DEBUG
        if HealthSamples.isRequested {
            try await store.requestAuthorization(toShare: HealthSamples.types, read: Self.readTypes)
            try await HealthSamples.write(to: store)
            return
        }
        #endif
        try await store.requestAuthorization(toShare: [], read: Self.readTypes)
    }

    // MARK: The check-in

    func signals(now: Date) async -> HealthSignals {
        guard isConnected else { return .none }
        let calendar = Calendar.current
        // Last night: from six in the evening before today, which also covers a late night.
        let night = calendar.date(byAdding: .hour, value: -6, to: calendar.startOfDay(for: now)) ?? now
        let month = calendar.date(byAdding: .day, value: -30, to: night) ?? night

        async let sleep = asleepHours(from: night, to: now)
        async let hrv = quantities(.heartRateVariabilitySDNN, unit: .secondUnit(with: .milli), from: month, to: now)
        async let resting = quantities(.restingHeartRate, unit: .count().unitDivided(by: .minute()), from: month, to: now)
        async let weights = quantities(.bodyMass, unit: .gramUnit(with: .kilo), from: calendar.startOfDay(for: now), to: now)
        let (hours, hrvSamples, restingSamples, weightSamples) = await (sleep, hrv, resting, weights)

        func split(_ samples: [(Date, Double)]) -> (today: [Double], baseline: [Double]) {
            (samples.filter { $0.0 >= night }.map(\.1), samples.filter { $0.0 < night }.map(\.1))
        }
        let hrvDays = split(hrvSamples)
        let restingDays = split(restingSamples)
        return HealthSignals(
            sleepHours: hours > 0 ? hours : nil,
            hrvChange: HealthMath.change(today: hrvDays.today, baseline: hrvDays.baseline, minimumBaseline: 10, relative: true),
            restingHrChange: HealthMath.change(today: restingDays.today, baseline: restingDays.baseline, minimumBaseline: 5, relative: false),
            weightKg: weightSamples.max { $0.0 < $1.0 }.map { WeightUnit.saved($0.1) }
        )
    }

    private func asleepHours(from start: Date, to end: Date) async -> Double {
        let asleep = Set(HKCategoryValueSleepAnalysis.allAsleepValues.map(\.rawValue))
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.categorySample(type: HKCategoryType(.sleepAnalysis),
                                         predicate: HKQuery.predicateForSamples(withStart: start, end: end))],
            sortDescriptors: []
        )
        let samples = (try? await descriptor.result(for: store)) ?? []
        let intervals = samples
            .filter { asleep.contains($0.value) }
            .map { DateInterval(start: max($0.startDate, start), end: max(min($0.endDate, end), max($0.startDate, start))) }
        return HealthMath.asleepHours(intervals)
    }

    private func quantities(_ identifier: HKQuantityTypeIdentifier, unit: HKUnit, from start: Date, to end: Date) async -> [(Date, Double)] {
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: HKQuantityType(identifier),
                                         predicate: HKQuery.predicateForSamples(withStart: start, end: end))],
            sortDescriptors: []
        )
        let samples = (try? await descriptor.result(for: store)) ?? []
        return samples.map { ($0.startDate, $0.quantity.doubleValue(for: unit)) }
    }

    // MARK: Workouts

    /// The recorded workout that overlaps the interval most, give or take a quarter hour at
    /// either end (a watch started late, or stopped after the cooldown).
    func workout(during interval: DateInterval) async -> HealthWorkout? {
        guard isConnected else { return nil }
        let slack: TimeInterval = 15 * 60
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.workout(HKQuery.predicateForSamples(withStart: interval.start.addingTimeInterval(-slack),
                                                               end: interval.end.addingTimeInterval(slack)))],
            sortDescriptors: []
        )
        let found = (try? await descriptor.result(for: store)) ?? []
        let best = found.max { a, b in
            overlap(a, interval) < overlap(b, interval)
        }
        guard let best, overlap(best, interval) > 0 else { return nil }
        return HealthWorkout(id: best.uuid, activity: best.workoutActivityType, start: best.startDate, duration: best.duration,
                             activeCalories: best.statistics(for: HKQuantityType(.activeEnergyBurned))?
                                 .sumQuantity()?.doubleValue(for: .kilocalorie()))
    }

    private func overlap(_ workout: HKWorkout, _ interval: DateInterval) -> TimeInterval {
        max(0, min(workout.endDate, interval.end).timeIntervalSince(max(workout.startDate, interval.start)))
    }

    /// Anchored, so a workout that reaches the phone late (a watch syncing hours after) still
    /// comes in, and one already imported never comes twice. The first import goes back a week.
    func newWorkouts(after anchor: Data?) async throws -> (workouts: [HealthWorkout], anchor: Data?) {
        guard isConnected else { return ([], anchor) }
        let weekAgo = Calendar.current.date(byAdding: .day, value: -7, to: .now) ?? .now
        let descriptor = HKAnchoredObjectQueryDescriptor(
            predicates: [.workout(HKQuery.predicateForSamples(withStart: weekAgo, end: nil))],
            anchor: anchor.flatMap { try? NSKeyedUnarchiver.unarchivedObject(ofClass: HKQueryAnchor.self, from: $0) }
        )
        let result = try await descriptor.result(for: store)
        let workouts = result.addedSamples
            .filter { $0.duration >= 5 * 60 }
            .map { workout in
                HealthWorkout(
                    id: workout.uuid,
                    activity: workout.workoutActivityType,
                    start: workout.startDate,
                    duration: workout.duration,
                    activeCalories: workout.statistics(for: HKQuantityType(.activeEnergyBurned))?
                        .sumQuantity()?.doubleValue(for: .kilocalorie())
                )
            }
        let next = try? NSKeyedArchiver.archivedData(withRootObject: result.newAnchor, requiringSecureCoding: true)
        return (workouts, next)
    }
}

private extension HKWorkoutActivityType {
    var kind: Workout.Kind {
        switch self {
        case .traditionalStrengthTraining, .functionalStrengthTraining, .coreTraining, .crossTraining:
            .strength
        case .yoga, .pilates, .flexibility, .mindAndBody, .taiChi, .cooldown, .preparationAndRecovery:
            .flexibility
        case .soccer, .basketball, .tennis, .americanFootball, .baseball, .volleyball, .badminton,
             .tableTennis, .pickleball, .golf, .hockey, .rugby, .softball, .squash, .racquetball,
             .boxing, .martialArts, .climbing, .surfingSports, .snowSports, .downhillSkiing, .snowboarding:
            .sports
        case .running, .walking, .cycling, .swimming, .hiking, .rowing, .elliptical, .stairClimbing,
             .stairs, .stepTraining, .highIntensityIntervalTraining, .mixedCardio, .jumpRope, .dance,
             .cardioDance, .crossCountrySkiing, .paddleSports, .wheelchairRunPace, .wheelchairWalkPace,
             .handCycling, .kickboxing:
            .cardio
        default:
            .other
        }
    }

    /// What a user would call it.
    var name: String {
        switch self {
        case .running: "Run"
        case .walking: "Walk"
        case .cycling: "Ride"
        case .swimming: "Swim"
        case .hiking: "Hike"
        case .rowing: "Row"
        case .elliptical: "Elliptical"
        case .stairClimbing, .stairs, .stepTraining: "Stairs"
        case .highIntensityIntervalTraining: "Intervals"
        case .mixedCardio: "Cardio"
        case .jumpRope: "Jump rope"
        case .dance, .cardioDance: "Dance"
        case .traditionalStrengthTraining: "Strength training"
        case .functionalStrengthTraining: "Functional strength"
        case .coreTraining: "Core"
        case .crossTraining: "Cross training"
        case .yoga: "Yoga"
        case .pilates: "Pilates"
        case .flexibility, .preparationAndRecovery: "Mobility"
        case .cooldown: "Cooldown"
        case .soccer: "Soccer"
        case .basketball: "Basketball"
        case .tennis: "Tennis"
        case .pickleball: "Pickleball"
        case .golf: "Golf"
        case .boxing: "Boxing"
        case .kickboxing: "Kickboxing"
        case .martialArts: "Martial arts"
        case .climbing: "Climbing"
        default: kind == .other ? "Workout" : kind.rawValue
        }
    }
}
