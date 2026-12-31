import Foundation

public enum DisplayText {
    public enum Separator: Sendable {
        case dot, comma
    }

    public static func joined(_ parts: [String], _ separator: Separator, locale: Locale = DisplayLocale.current) -> String {
        let between = switch separator {
        case .dot: " · "
        case .comma: comma(locale)
        }
        let direction = locale.isArabic && parts.count > 1 ? "\u{200F}" : ""
        return direction + parts.map { isolated($0, locale: locale) }.joined(separator: between)
    }

    private static func comma(_ locale: Locale) -> String {
        switch locale.language.languageCode {
        case .arabic: "، "
        case .japanese, .chinese: "、"
        default: ", "
        }
    }

    public static func percent(_ value: Double, locale: Locale = DisplayLocale.current) -> String {
        percent(value.formatted(.number.precision(.fractionLength(0)).locale(locale)), locale: locale)
    }

    public static func percent(_ number: String, locale: Locale = DisplayLocale.current) -> String {
        locale.language.languageCode == .turkish ? "%" + number : number + "%"
    }

    public static func unbroken(_ text: String) -> String {
        text.replacing(" ", with: "\u{A0}")
    }

    public static func keepingCount(_ text: String) -> String {
        text.replacing(" ", with: "\u{A0}", maxReplacements: 1)
    }

    public static func isolated(_ text: String, locale: Locale = DisplayLocale.current) -> String {
        locale.isArabic ? "\u{2068}\(text)\u{2069}" : text
    }
}
