import Foundation

public enum CostFormatter {
    public static func currency(_ value: Double, code: String = "USD") -> String {
        value.formatted(
            FloatingPointFormatStyle<Double>.Currency(code: code, locale: Locale(identifier: "en_US"))
                .precision(.fractionLength(2))
        )
    }

    public static func tokens(_ value: Int) -> String {
        let units: [(limit: Double, suffix: String)] = [(1_000, "K"), (1_000_000, "M"), (1_000_000_000, "B")]
        let magnitude = Double(abs(value))
        guard var index = units.lastIndex(where: { magnitude >= $0.limit }) else { return String(value) }
        func rounded(_ index: Int) -> Double {
            (Double(value) / units[index].limit * 10).rounded() / 10
        }
        if abs(rounded(index)) >= 1000, index < units.count - 1 { index += 1 }
        return String(format: "%.1f%@", locale: Locale(identifier: "en_US_POSIX"), rounded(index), units[index].suffix)
    }

    public static func share(_ value: Double, locale: Locale = DisplayLocale.current) -> String {
        DisplayText.percent(String(format: "%.0f", locale: Locale(identifier: "en_US_POSIX"), value * 100), locale: locale)
    }
}
