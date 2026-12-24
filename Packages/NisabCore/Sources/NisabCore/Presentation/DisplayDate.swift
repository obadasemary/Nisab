import Foundation

public enum DisplayDate {
    public enum Style: Sendable {
        case monthDay, monthDayYear, time, monthDayTime
    }

    public static func text(
        _ date: Date, _ style: Style, timeZone: TimeZone = .current, locale: Locale = DisplayLocale.current
    ) -> String {
        let formatter = DateFormatter()
        formatter.locale = DisplayLocale.fixedEnglish(or: locale)
        if locale.language.languageCode == .english {
            formatter.dateFormat = style.englishFormat
        } else {
            formatter.setLocalizedDateFormatFromTemplate(style.template)
        }
        formatter.timeZone = timeZone
        return formatter.string(from: date)
    }
}

extension FormatStyle where Self == Date.FormatStyle {
    public static func display(locale: Locale = DisplayLocale.current, timeZone: TimeZone = .current) -> Date.FormatStyle {
        Date.FormatStyle(locale: locale, calendar: locale.displayCalendar(timeZone: timeZone), timeZone: timeZone)
    }
}

extension Locale {
    public func displayCalendar(timeZone: TimeZone = .current) -> Calendar {
        var calendar = self.calendar
        calendar.timeZone = timeZone
        return calendar
    }
}

private extension DisplayDate.Style {
    var englishFormat: String {
        switch self {
        case .monthDay: "MMM d"
        case .monthDayYear: "MMM d, yyyy"
        case .time: "h:mm a"
        case .monthDayTime: "MMM d, h:mm a"
        }
    }

    var template: String {
        switch self {
        case .monthDay: "MMMd"
        case .monthDayYear: "yMMMd"
        case .time: "jmm"
        case .monthDayTime: "MMMdjmm"
        }
    }
}
