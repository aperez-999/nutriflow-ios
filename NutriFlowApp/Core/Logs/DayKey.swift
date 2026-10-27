import Foundation

/// A calendar day as the website stores it: `yyyy-MM-dd` in the user's time zone.
/// Check-ins are keyed by it, and logs are grouped by it.
struct DayKey: Hashable, Comparable, Codable, CustomStringConvertible {
    let rawValue: String

    init(_ date: Date, calendar: Calendar = .current) {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        rawValue = String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    init?(rawValue: String) {
        guard rawValue.wholeMatch(of: /\d{4}-\d{2}-\d{2}/) != nil else { return nil }
        self.rawValue = rawValue
    }

    init(from decoder: any Decoder) throws {
        let value = try decoder.singleValueContainer().decode(String.self)
        guard let key = DayKey(rawValue: value) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Not a day key: \(value)"))
        }
        self = key
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }

    /// Midnight at the start of this day.
    func startDate(calendar: Calendar = .current) -> Date {
        let numbers = rawValue.split(separator: "-").compactMap { Int($0) }
        let parts = DateComponents(year: numbers[0], month: numbers[1], day: numbers[2])
        return calendar.date(from: parts) ?? .now
    }

    /// Noon on this day: how the website stores a log's date, so it never slips a day across time zones.
    func storedDate(calendar: Calendar = .current) -> Date {
        // Set the clock to 12:00 rather than adding 12 hours: on the days clocks change,
        // midnight plus 12 hours is 11:00 or 13:00.
        calendar.date(bySettingHour: 12, minute: 0, second: 0, of: startDate(calendar: calendar)) ?? .now
    }

    func adding(days: Int, calendar: Calendar = .current) -> DayKey {
        DayKey(calendar.date(byAdding: .day, value: days, to: startDate(calendar: calendar)) ?? .now, calendar: calendar)
    }

    static func < (lhs: DayKey, rhs: DayKey) -> Bool { lhs.rawValue < rhs.rawValue }

    var description: String { rawValue }
}
