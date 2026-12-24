import Foundation

enum ShareRange: Sendable, Equatable {
    case today
    case days(Int)
    case since(dayKey: String)

    init(overview: CostOverview, days: Int) {
        if overview.hasShortHistory, let first = overview.firstDataDay {
            self = .since(dayKey: first)
        } else {
            self = .days(days)
        }
    }

    func text(locale: Locale = DisplayLocale.current) -> String {
        switch self {
        case .today:
            return String(localized: LocalizedStringResource("share.range.today", defaultValue: "Today", locale: locale, bundle: .core, comment: "Period of the shared image"))
        case let .days(days):
            return String(localized: LocalizedStringResource("share.range.days", defaultValue: "\(days) days", locale: locale, bundle: .core, comment: "Period of the shared image"))
        case let .since(dayKey):
            let day = Self.dateText(dayKey, .monthDay, locale: locale)
            return String(localized: LocalizedStringResource("Since \(day)", locale: locale, bundle: .core, comment: "Period of the shared image"))
        }
    }

    func previewTitle(locale: Locale = DisplayLocale.current) -> String {
        switch self {
        case .today:
            return String(localized: LocalizedStringResource("AI usage · Today", locale: locale, bundle: .core, comment: "Title of the shared image"))
        case let .days(days):
            return String(localized: LocalizedStringResource("AI usage · last \(days) days", locale: locale, bundle: .core, comment: "Title of the shared image"))
        case let .since(dayKey):
            let day = Self.dateText(dayKey, .monthDay, locale: locale)
            return String(localized: LocalizedStringResource("AI usage · Since \(day)", locale: locale, bundle: .core, comment: "Title of the shared image"))
        }
    }

    func emptyModelsText(locale: Locale = DisplayLocale.current) -> String {
        switch self {
        case .today:
            return String(localized: LocalizedStringResource("No priced model usage today", locale: locale, bundle: .core))
        case let .days(days):
            return String(localized: LocalizedStringResource("No priced model usage in the last \(days) days", locale: locale, bundle: .core))
        case let .since(dayKey):
            let day = Self.dateText(dayKey, .monthDay, locale: locale)
            return String(localized: LocalizedStringResource("No priced model usage since \(day)", locale: locale, bundle: .core, comment: "A day, such as Nov 3"))
        }
    }

    static func dateText(_ dayKey: String, _ style: DisplayDate.Style, locale: Locale) -> String {
        guard let date = CostCalendar(timeZone: .gmt).interval(forDayKey: dayKey)?.start else { return dayKey }
        return DisplayDate.text(date, style, timeZone: .gmt, locale: locale)
    }
}
