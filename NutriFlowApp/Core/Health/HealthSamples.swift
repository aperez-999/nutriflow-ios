#if DEBUG
import HealthKit

/// Sample data for trying Apple Health in the Simulator, which has no watch. Launched with
/// `-seedHealth`, turning Health on writes a month of HRV and resting heart rate, last
/// night's sleep, and a hard run an hour ago. This morning reads as a rough one: HRV well
/// under the month's average and resting heart rate up. Debug builds only.
enum HealthSamples {
    static var isRequested: Bool { CommandLine.arguments.contains("-seedHealth") }

    private static let hrv = HKQuantityType(.heartRateVariabilitySDNN)
    private static let resting = HKQuantityType(.restingHeartRate)
    private static let energy = HKQuantityType(.activeEnergyBurned)
    private static let sleep = HKCategoryType(.sleepAnalysis)
    private static let weight = HKQuantityType(.bodyMass)

    static let types: Set<HKSampleType> = [hrv, resting, energy, sleep, weight, HKObjectType.workoutType()]

    static func write(to store: HKHealthStore, now: Date = .now) async throws {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        let milliseconds = HKUnit.secondUnit(with: .milli)
        let beats = HKUnit.count().unitDivided(by: .minute())

        func at(_ day: Int, hour: Double) -> Date {
            (calendar.date(byAdding: .day, value: day, to: today) ?? today).addingTimeInterval(hour * 3600)
        }
        func quantity(_ type: HKQuantityType, _ value: Double, _ unit: HKUnit, _ date: Date) -> HKQuantitySample {
            HKQuantitySample(type: type, quantity: HKQuantity(unit: unit, doubleValue: value), start: date, end: date)
        }

        var samples: [HKSample] = (1...30).flatMap { day in
            [quantity(hrv, 60 + Double(day % 5 - 2), milliseconds, at(-day, hour: 3)),
             quantity(resting, 55 + Double(day % 3 - 1), beats, at(-day, hour: 7))]
        }
        let thisMorning = min(at(0, hour: 3), now.addingTimeInterval(-60))
        samples.append(quantity(hrv, 47, milliseconds, thisMorning))
        samples.append(quantity(resting, 62, beats, thisMorning))
        samples.append(quantity(weight, 76.4, .gramUnit(with: .kilo), max(today, now.addingTimeInterval(-120))))
        samples.append(HKCategorySample(type: sleep, value: HKCategoryValueSleepAnalysis.asleepCore.rawValue,
                                        start: at(-1, hour: 23 + 10.0 / 60), end: min(at(0, hour: 6 + 40.0 / 60), now)))
        try await store.save(samples)

        let start = now.addingTimeInterval(-75 * 60)
        let end = start.addingTimeInterval(45 * 60)
        let configuration = HKWorkoutConfiguration()
        configuration.activityType = .running
        let builder = HKWorkoutBuilder(healthStore: store, configuration: configuration, device: .local())
        try await builder.beginCollection(at: start)
        try await builder.addSamples([HKQuantitySample(type: energy, quantity: HKQuantity(unit: .kilocalorie(), doubleValue: 480),
                                                       start: start, end: end)])
        try await builder.endCollection(at: end)
        _ = try await builder.finishWorkout()
    }
}
#endif
