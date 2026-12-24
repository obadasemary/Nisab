import Foundation

public struct CostCalendar: Sendable, Equatable {
    private static let locale = Locale(identifier: "en_US_POSIX")

    public let timeZone: TimeZone
    private let calendar: Calendar

    public init(timeZone: TimeZone) {
        self.timeZone = timeZone
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        calendar.locale = Self.locale
        self.calendar = calendar
    }

    public func dayKey(for date: Date) -> String {
        key(for: date)
    }

    public func interval(forDayKey key: String) -> DateInterval? {
        guard let components = Self.components(from: key),
              let date = calendar.date(from: components) else { return nil }
        guard let interval = calendar.dateInterval(of: .day, for: date),
              self.key(for: interval.start) == key else { return nil }
        return interval
    }

    public func weekday(forDayKey key: String) -> Int? {
        interval(forDayKey: key).map { calendar.component(.weekday, from: $0.start) }
    }

    public func daysInMonth(forDayKey key: String) -> Int? {
        interval(forDayKey: key).flatMap { calendar.range(of: .day, in: .month, for: $0.start)?.count }
    }

    private func key(for date: Date) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    private static func components(from key: String) -> DateComponents? {
        let fields = key.split(separator: "-", omittingEmptySubsequences: false)
        guard fields.count == 3, fields[0].count == 4, fields[1].count == 2, fields[2].count == 2,
              fields.allSatisfy({ $0.allSatisfy { $0.isASCII && $0.isNumber } }),
              let year = Int(fields[0]), let month = Int(fields[1]), let day = Int(fields[2]) else { return nil }
        return DateComponents(year: year, month: month, day: day)
    }

    public func dayKeys(endingAt key: String, count: Int) -> [String] {
        guard count > 0, let end = interval(forDayKey: key)?.start else { return [] }
        return (0..<count).reversed().compactMap { offset in
            calendar.date(byAdding: .day, value: -offset, to: end).map(key(for:))
        }
    }
}
