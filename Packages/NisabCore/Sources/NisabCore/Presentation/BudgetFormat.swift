import Foundation

public struct BudgetFormat: Sendable {
    private let decimalSeparator: String

    public init(region: Locale = .current) {
        let separator = region.decimalSeparator ?? "."
        decimalSeparator = separator == "٫" ? "." : separator
    }

    public func shownText(_ amount: Double?, locale: Locale = DisplayLocale.current) -> String {
        amount.map { CostFormatter.currency($0, locale: locale) } ?? ""
    }

    public func editText(_ amount: Double?) -> String {
        guard let amount else { return "" }
        let style = FloatingPointFormatStyle<Double>(locale: Locale(identifier: "en_US_POSIX")).grouping(.never).precision(.fractionLength(0...2))
        return amount.formatted(style).replacingOccurrences(of: ".", with: decimalSeparator)
    }

    public func amount(typed text: String, keeping current: Double?) -> Double? {
        if text.allSatisfy(\.isWhitespace) { return nil }
        if text == editText(current) { return current }
        return (try? parse(text)) ?? current
    }

    public func parse(_ value: String) throws -> Double {
        var text = String(String.UnicodeScalarView(value.unicodeScalars.filter { !$0.properties.isWhitespace && !$0.properties.isBidiControl }))
        let hasDollar = text.hasPrefix("$")
        if hasDollar {
            text.removeFirst()
        } else if text.hasSuffix("$") {
            text.removeLast()
        }
        let plain = try Self.westernized(text)
        guard let amount = Double(try normalized(plain, hasDollar: hasDollar)) else { throw CocoaError(.formatting) }
        return amount
    }

    private static func westernized(_ text: String) throws -> String {
        var result = ""
        for scalar in text.unicodeScalars {
            if scalar.properties.generalCategory == .decimalNumber, let digit = Character(scalar).wholeNumberValue {
                result += String(digit)
            } else if scalar == "." || scalar == "," || scalar == "٬" {
                result.unicodeScalars.append(scalar)
            } else if scalar == "’" || scalar == "'" {
                result += "٬"
            } else if scalar == "٫" {
                result += "."
            } else {
                throw CocoaError(.formatting)
            }
        }
        return result
    }

    private func normalized(_ text: String, hasDollar: Bool) throws -> String {
        let separators = text.filter(Self.isSeparator)
        guard let last = separators.last, let point = text.lastIndex(of: last) else { return text }
        let isRepeated = separators.filter { $0 == last }.count > 1
        if Set(separators).count > 1 {
            guard !isRepeated, last != "٬" else { throw CocoaError(.formatting) }
            return try Self.joinedGroups(text[..<point]) + "." + text[text.index(after: point)...]
        }
        if !isRepeated, last != "٬", isDecimal(last, in: text, hasDollar: hasDollar) {
            return text.replacing(String(last), with: ".")
        }
        return try Self.joinedGroups(text[...])
    }

    private static func isSeparator(_ character: Character) -> Bool {
        character == "." || character == "," || character == "٬"
    }

    private static func joinedGroups(_ text: Substring) throws -> String {
        let groups = text.split(omittingEmptySubsequences: false, whereSeparator: isSeparator)
        guard Set(text.filter(isSeparator)).count == 1,
              let first = groups.first, first.count <= 3, first.contains(where: { $0 != "0" }),
              groups.dropFirst().allSatisfy({ $0.count == 3 }) else { throw CocoaError(.formatting) }
        return groups.joined()
    }

    private func isDecimal(_ separator: Character, in text: String, hasDollar: Bool) -> Bool {
        let followers = text.reversed().prefix { $0 != separator }.count
        let isZeroBefore = text.prefix { $0 != separator }.allSatisfy { $0 == "0" }
        guard followers == 3, !isZeroBefore else { return true }
        return String(separator) == (hasDollar ? "." : decimalSeparator)
    }
}
