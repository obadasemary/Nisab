import Foundation

public enum DisplayDuration {
    public static func text(_ duration: AlertDuration, locale: Locale = DisplayLocale.current) -> String {
        switch duration {
        case let .minutes(minutes): self.minutes(minutes, locale)
        case .hours(let hours, minutes: 0): self.hours(hours, locale)
        case let .hours(hours, minutes): pair(self.hours(hours, locale), self.minutes(minutes, locale), locale)
        case .days(let days, hours: 0): self.days(days, locale)
        case let .days(days, hours): pair(self.days(days, locale), self.hours(hours, locale), locale)
        }
    }

    public static func short(_ duration: AlertDuration, locale: Locale = DisplayLocale.current) -> String {
        switch duration {
        case let .minutes(minutes): shortMinutes(minutes, locale)
        case .hours(let hours, minutes: 0): shortHours(hours, locale)
        case let .hours(hours, minutes): shortPair(shortHours(hours, locale), shortMinutes(minutes, locale), locale)
        case .days(let days, hours: 0): shortDays(days, locale)
        case let .days(days, hours): shortPair(shortDays(days, locale), shortHours(hours, locale), locale)
        }
    }

    static func text(seconds: Int, locale: Locale) -> String {
        text(AlertDuration(seconds: seconds), locale: locale)
    }

    private static func days(_ count: Int, _ locale: Locale) -> String {
        String(localized: LocalizedStringResource(
            "duration.days", defaultValue: "\(count)d", locale: locale, bundle: .core, comment: "Days, always after a word such as 'in'"
        ))
    }

    private static func hours(_ count: Int, _ locale: Locale) -> String {
        String(localized: LocalizedStringResource(
            "duration.hours", defaultValue: "\(count)h", locale: locale, bundle: .core, comment: "Hours, always after a word such as 'in'"
        ))
    }

    private static func minutes(_ count: Int, _ locale: Locale) -> String {
        String(localized: LocalizedStringResource(
            "duration.minutes", defaultValue: "\(count)m", locale: locale, bundle: .core, comment: "Minutes, always after a word such as 'in'"
        ))
    }

    private static func pair(_ larger: String, _ smaller: String, _ locale: Locale) -> String {
        String(localized: LocalizedStringResource(
            "duration.pair", defaultValue: "\(larger) \(smaller)", locale: locale, bundle: .core, comment: "Two durations together, such as 2d 3h"
        ))
    }

    private static func shortDays(_ count: Int, _ locale: Locale) -> String {
        String(localized: LocalizedStringResource(
            "duration.short.days", defaultValue: "\(count)d", locale: locale, bundle: .core, comment: "Days left, shown alone where space is tight"
        ))
    }

    private static func shortHours(_ count: Int, _ locale: Locale) -> String {
        String(localized: LocalizedStringResource(
            "duration.short.hours", defaultValue: "\(count)h", locale: locale, bundle: .core, comment: "Hours left, shown alone where space is tight"
        ))
    }

    private static func shortMinutes(_ count: Int, _ locale: Locale) -> String {
        String(localized: LocalizedStringResource(
            "duration.short.minutes", defaultValue: "\(count)m", locale: locale, bundle: .core, comment: "Minutes left, shown alone where space is tight"
        ))
    }

    private static func shortPair(_ larger: String, _ smaller: String, _ locale: Locale) -> String {
        String(localized: LocalizedStringResource(
            "duration.short.pair", defaultValue: "\(larger) \(smaller)", locale: locale, bundle: .core,
            comment: "Two short durations shown alone, such as 2d 3h"
        ))
    }
}
