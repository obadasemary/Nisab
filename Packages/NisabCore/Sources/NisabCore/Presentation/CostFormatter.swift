import Foundation

public enum CostFormatter {
    public static func currency(_ value: Double, code: String = "USD", locale: Locale = DisplayLocale.current) -> String {
        let style = FloatingPointFormatStyle<Double>.Currency(code: code, locale: DisplayLocale.numbers(for: locale))
            .precision(.fractionLength(2))
        guard code != "USD" else {
            return value.formatted(style.presentation(.narrow)).replacingOccurrences(of: "US$", with: "$")
        }
        let text = value.formatted(style)
        let looksLikeUSDollars = text.contains("$") && (locale.isArabic || !text.contains(where: \.isLetter))
        return looksLikeUSDollars ? value.formatted(style.presentation(.isoCode)) : text
    }

    public static func tokens(_ value: Int, locale: Locale = DisplayLocale.current) -> String {
        let units: [(limit: Double, suffix: String)] = [(1_000, "K"), (1_000_000, "M"), (1_000_000_000, "B")]
        let magnitude = Double(abs(value))
        guard var index = units.lastIndex(where: { magnitude >= $0.limit }) else { return String(value) }
        func rounded(_ index: Int) -> Double {
            (Double(value) / units[index].limit * 10).rounded() / 10
        }
        if abs(rounded(index)) >= 1000, index < units.count - 1 { index += 1 }
        let number = rounded(index).formatted(.number.precision(.fractionLength(1)).grouping(.never).locale(DisplayLocale.numbers(for: locale)))
        return number + units[index].suffix
    }

    public static func share(_ value: Double, locale: Locale = DisplayLocale.current) -> String {
        DisplayText.percent(String(format: "%.0f", locale: Locale(identifier: "en_US_POSIX"), value * 100), locale: locale)
    }
}
