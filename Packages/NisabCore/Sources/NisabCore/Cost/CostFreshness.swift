import Foundation

public enum CostFreshness {
    public static let staleAfter: TimeInterval = 7800

    public static func isStale(capturedAt: Date, now: Date) -> Bool {
        now.timeIntervalSince(capturedAt) > staleAfter
    }

    public static func staleMessage(
        capturedAt: [Date], providers: [String] = [], now: Date, timeZone: TimeZone = .current, locale: Locale = DisplayLocale.current
    ) -> String? {
        guard let oldest = capturedAt.filter({ isStale(capturedAt: $0, now: now) }).min() else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let style: DisplayDate.Style = calendar.isDate(oldest, inSameDayAs: now) ? .time : .monthDayTime
        let time = DisplayDate.text(oldest, style, timeZone: timeZone, locale: locale)
        if !providers.isEmpty {
            let names = DisplayText.joined(providers, .comma, locale: locale)
            return String(localized: LocalizedStringResource(
                "\(names): Cost data from \(time)", locale: locale, bundle: .core, comment: "Provider names, then a time"
            ))
        }
        return String(localized: LocalizedStringResource("Cost data from \(time)", locale: locale, bundle: .core, comment: "When the cost data was read, not where it came from"))
    }
}
