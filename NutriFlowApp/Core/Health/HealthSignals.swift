import Foundation

/// What Apple Health measured about last night and this morning, ready for the check-in.
/// Each part is nil when there was nothing to measure (no watch, or not worn to bed).
struct HealthSignals: Equatable {
    /// Hours asleep last night.
    var sleepHours: Double?
    /// Heart rate variability against the person's own 30-day average, in percent.
    var hrvChange: Double?
    /// Resting heart rate against its 30-day average, in beats per minute.
    var restingHrChange: Double?
    /// This morning's weight from a smart scale, in kilograms.
    var weightKg: Double?

    static let none = HealthSignals()

    var isEmpty: Bool { self == .none }

    /// Fills a check-in with what was measured. Sleep only goes in when the person hasn't
    /// set it themselves; the heart numbers are always the latest.
    func applied(to checkIn: CheckIn, keepingSleep: Bool) -> CheckIn {
        var filled = checkIn
        if !keepingSleep, let sleepHours {
            filled.sleepHours = CheckIn.sleepRange.clamped(((sleepHours * 2).rounded()) / 2)
        }
        filled.hrvChange = hrvChange ?? filled.hrvChange
        filled.restingHrChange = restingHrChange ?? filled.restingHrChange
        return filled
    }

    /// "7 h 20 min asleep. HRV 12% under your usual." Only what was measured.
    var summary: String? {
        var parts: [String] = []
        if let sleepHours {
            let minutes = Int((sleepHours * 60).rounded())
            parts.append("\(minutes / 60) h \(minutes % 60) min asleep.")
        }
        if let hrvChange {
            parts.append(Self.change(Int(hrvChange.rounded()), unit: "%", subject: "HRV"))
        }
        if let restingHrChange {
            parts.append(Self.change(Int(restingHrChange.rounded()), unit: " bpm", subject: "Resting heart rate"))
        }
        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }

    private static func change(_ value: Int, unit: String, subject: String) -> String {
        switch value {
        case 0: "\(subject) right at your usual."
        case ..<0: "\(subject) \(-value)\(unit) under your usual."
        default: "\(subject) \(value)\(unit) above your usual."
        }
    }
}

/// The arithmetic behind the signals, kept apart from HealthKit so it can be tested.
enum HealthMath {
    /// Time asleep across overlapping records (a watch and a phone often both log the night).
    static func asleepHours(_ intervals: [DateInterval]) -> Double {
        let sorted = intervals.sorted { $0.start < $1.start }
        var total: TimeInterval = 0
        var current: DateInterval?
        for interval in sorted {
            if let open = current, interval.start <= open.end {
                current = DateInterval(start: open.start, end: max(open.end, interval.end))
            } else {
                total += current?.duration ?? 0
                current = interval
            }
        }
        total += current?.duration ?? 0
        return total / 3600
    }

    /// How far today's readings sit from the person's usual. Nil without enough history to
    /// know what usual is.
    static func change(today: [Double], baseline: [Double], minimumBaseline: Int, relative: Bool) -> Double? {
        guard !today.isEmpty, baseline.count >= minimumBaseline else { return nil }
        let latest = today.reduce(0, +) / Double(today.count)
        let usual = baseline.reduce(0, +) / Double(baseline.count)
        guard usual > 0 else { return nil }
        let change = relative ? (latest - usual) / usual * 100 : latest - usual
        return (change * 10).rounded() / 10
    }
}

extension ClosedRange where Bound: Comparable {
    func clamped(_ value: Bound) -> Bound {
        Swift.min(Swift.max(value, lowerBound), upperBound)
    }
}
