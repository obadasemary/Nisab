import Foundation

public struct ResetCreditCalendarEvent: Sendable, Equatable {
    public let title: String
    public let startDate: Date
    public let endDate: Date
    public let alertOffset: TimeInterval
    public let notes: String

    public init?(
        line: CreditsCardLine,
        providerName: String,
        now: Date,
        locale: Locale = DisplayLocale.current,
        timeZone: TimeZone = .current
    ) {
        guard let credits = line.resetCredits, credits.available > 0,
              let expiry = credits.nextExpiresAt else { return nil }
        let remaining = expiry.timeIntervalSince(now)
        guard remaining > 3600 else { return nil }
        title = String(localized: LocalizedStringResource("\(providerName) reset credit expires", locale: locale, bundle: .core, comment: "Calendar event title"))
        startDate = expiry.addingTimeInterval(remaining > 86400 ? -86400 : -3600)
        endDate = startDate.addingTimeInterval(15 * 60)
        alertOffset = 0
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = timeZone
        formatter.dateStyle = .full
        formatter.timeStyle = .short
        let day = formatter.string(from: expiry)
        notes = String(localized: LocalizedStringResource("Reset credit expires on \(day).", locale: locale, bundle: .core, comment: "Calendar event notes"))
    }
}
