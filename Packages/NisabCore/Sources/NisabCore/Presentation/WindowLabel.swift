import Foundation

public enum WindowLabel {
    public static func text(_ label: String, locale: Locale = DisplayLocale.current) -> String {
        switch label {
        case "Session": String(localized: LocalizedStringResource("window.session", defaultValue: "Session", locale: locale, bundle: .core, comment: "Name of a limit"))
        case "Weekly": String(localized: LocalizedStringResource("window.weekly", defaultValue: "Weekly", locale: locale, bundle: .core, comment: "Name of a limit"))
        case "Total": String(localized: LocalizedStringResource("window.total", defaultValue: "Total", locale: locale, bundle: .core, comment: "Name of a limit"))
        default: label
        }
    }
}
