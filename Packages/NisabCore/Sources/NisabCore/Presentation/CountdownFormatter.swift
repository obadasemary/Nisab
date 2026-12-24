import Foundation

public enum CountdownFormatter {
    public static func resets(_ resetsAt: Date, now: Date, locale: Locale = DisplayLocale.current) -> String {
        let seconds = Int(resetsAt.timeIntervalSince(now))
        guard seconds > 60 else {
            return String(localized: LocalizedStringResource("resetting…", locale: locale, bundle: .core))
        }
        let remaining = DisplayDuration.text(seconds: seconds, locale: locale)
        return String(localized: LocalizedStringResource("resets in \(remaining)", locale: locale, bundle: .core, comment: "Time until the limit resets, such as 2d 3h"))
    }

    public static func remaining(_ date: Date, now: Date, locale: Locale = DisplayLocale.current) -> String {
        let seconds = Int(date.timeIntervalSince(now))
        guard seconds > 60 else {
            return String(localized: LocalizedStringResource("now", locale: locale, bundle: .core, comment: "Shown instead of the time left"))
        }
        return DisplayDuration.text(seconds: seconds, locale: locale)
    }

    public static func short(_ date: Date, now: Date, locale: Locale = DisplayLocale.current) -> String {
        let seconds = Int(date.timeIntervalSince(now))
        guard seconds > 60 else { return remaining(date, now: now, locale: locale) }
        return DisplayDuration.short(AlertDuration(seconds: seconds), locale: locale)
    }
}
