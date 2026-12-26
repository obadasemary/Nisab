import Foundation

public struct CreditsCardLine: Sendable, Equatable {
    public let label: String
    public let value: String
    public let secondary: String?
    public let resetCredits: ResetCredits?

    public init(label: String, value: String, secondary: String?, resetCredits: ResetCredits? = nil) {
        self.label = label
        self.value = value
        self.secondary = secondary
        self.resetCredits = resetCredits
    }
}

public enum CreditsCard {
    public static let resetCreditsLabel = "Limit Reset Credits"

    private static let expiryPrefix = "Expires "
    private static let resetPrefix = "Resets "
    private static let extraUsagePeriod = "Extra usage"

    public static func lines(
        details: [DetailSection],
        credits: ProviderCredits?,
        now: Date,
        timeZone: TimeZone = .current,
        locale: Locale = DisplayLocale.current
    ) -> [CreditsCardLine] {
        let rows = details.flatMap(\.rows)
        var result = rows.map { row in
            isResetRow(row)
                ? resetRow(row, resets: credits?.resetCredits, now: now, timeZone: timeZone, locale: locale)
                : line(row, label: DisplayText.isolated(row.label, locale: locale), timeZone: timeZone, locale: locale)
        }
        guard let credits else { return result }
        let hasResetRow = rows.contains(where: isResetRow)
        if !hasResetRow, let line = resetLine(credits.resetCredits, now: now, locale: locale) { result.append(line) }
        if let line = balanceLine(credits.balance, locale: locale) { result.append(line) }
        if let line = extraUsageLine(credits.extraUsage, locale: locale) { result.append(line) }
        return result
    }

    private static func isResetRow(_ row: DetailRow) -> Bool {
        row.label.caseInsensitiveCompare(resetCreditsLabel) == .orderedSame
    }

    private static func resetRow(_ row: DetailRow, resets: ResetCredits?, now: Date, timeZone: TimeZone, locale: Locale) -> CreditsCardLine {
        guard locale.language.languageCode != .english else {
            return line(row, label: row.label, resets: resets, timeZone: timeZone, locale: locale)
        }
        return resetLine(resets, now: now, locale: locale)
            ?? line(row, label: resetCreditsText(locale), resets: resets, timeZone: timeZone, locale: locale)
    }

    private static func line(
        _ row: DetailRow, label: String, resets: ResetCredits? = nil, timeZone: TimeZone, locale: Locale
    ) -> CreditsCardLine {
        CreditsCardLine(
            label: label,
            value: DisplayText.isolated(row.value, locale: locale),
            secondary: dated(row.secondaryValue, timeZone: timeZone, locale: locale),
            resetCredits: resets
        )
    }

    private static func resetCreditsText(_ locale: Locale) -> String {
        String(localized: LocalizedStringResource("Limit Reset Credits", locale: locale, bundle: .core))
    }

    private static func dated(_ secondary: String?, timeZone: TimeZone, locale: Locale) -> String? {
        guard let secondary else { return nil }
        if let day = day(in: secondary, after: expiryPrefix, timeZone: timeZone, locale: locale) {
            return String(localized: LocalizedStringResource("Expires \(day)", locale: locale, bundle: .core, comment: "The day a reset credit expires"))
        }
        if let day = day(in: secondary, after: resetPrefix, timeZone: timeZone, locale: locale) {
            return String(localized: LocalizedStringResource("Resets \(day)", locale: locale, bundle: .core, comment: "The day a credit balance resets"))
        }
        return DisplayText.isolated(secondary, locale: locale)
    }

    private static func day(in text: String, after prefix: String, timeZone: TimeZone, locale: Locale) -> String? {
        guard text.hasPrefix(prefix), let date = parse(String(text.dropFirst(prefix.count))) else { return nil }
        return DisplayDate.text(date, .monthDayYear, timeZone: timeZone, locale: locale)
    }

    private static func parse(_ timestamp: String) -> Date? {
        let plain = ISO8601DateFormatter()
        if let date = plain.date(from: timestamp) { return date }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return fractional.date(from: timestamp)
    }

    private static func resetLine(_ resets: ResetCredits?, now: Date, locale: Locale) -> CreditsCardLine? {
        guard let resets, resets.available > 0 else { return nil }
        let secondary = resets.nextExpiresAt.map { nextExpiry($0, now: now, locale: locale) }
        let value = String(localized: LocalizedStringResource("\(resets.available) available", locale: locale, bundle: .core, comment: "Number of reset credits"))
        return CreditsCardLine(label: resetCreditsText(locale), value: value, secondary: secondary, resetCredits: resets)
    }

    private static func nextExpiry(_ date: Date, now: Date, locale: Locale) -> String {
        guard date > now else {
            return String(localized: LocalizedStringResource(
                "the next one has expired", locale: locale, bundle: .core, comment: "The next reset credit to expire has already expired"
            ))
        }
        let seconds = Int(date.timeIntervalSince(now))
        guard seconds >= 60 else {
            return String(localized: LocalizedStringResource(
                "next expires in less than a minute", locale: locale, bundle: .core, comment: "The next reset credit expires within a minute"
            ))
        }
        let remaining = DisplayDuration.text(seconds: seconds, locale: locale)
        return String(localized: LocalizedStringResource("next expires in \(remaining)", locale: locale, bundle: .core, comment: "The next reset credit to expire"))
    }

    private static func balanceLine(_ balance: ProviderCredits.Balance?, locale: Locale) -> CreditsCardLine? {
        guard let balance, balance.creditsAvailable || balance.remaining > 0 else { return nil }
        let remaining = number(balance.remaining, locale: locale)
        let label = String(localized: LocalizedStringResource("Credits", locale: locale, bundle: .core))
        let value = String(localized: LocalizedStringResource("\(remaining) remaining", locale: locale, bundle: .core, comment: "Credits left"))
        return CreditsCardLine(label: label, value: value, secondary: nil)
    }

    private static func extraUsageLine(_ usage: ProviderCredits.ExtraUsage?, locale: Locale) -> CreditsCardLine? {
        guard let usage, usage.limit > 0 || usage.used > 0 || (usage.balance ?? 0) > 0 else { return nil }
        let label = extraUsageLabel(usage.period, locale: locale)
        let balance = usage.balance.flatMap { $0 > 0 ? $0 : nil }
        if let code = usage.currencyCode, isCurrencyCode(code) {
            let limit = usage.limit > 0 ? CostFormatter.currency(usage.limit, code: code, locale: locale) : nil
            return CreditsCardLine(
                label: label,
                value: spent(CostFormatter.currency(usage.used, code: code, locale: locale), of: limit, locale: locale),
                secondary: balance.map { amount in
                    let amount = CostFormatter.currency(amount, code: code, locale: locale)
                    return String(localized: LocalizedStringResource("\(amount) balance", locale: locale, bundle: .core, comment: "Money left"))
                }
            )
        }
        return CreditsCardLine(
            label: label,
            value: creditsUsed(number(usage.used, locale: locale), of: usage.limit > 0 ? number(usage.limit, locale: locale) : nil, locale: locale),
            secondary: balance.map { amount in
                let amount = number(amount, locale: locale)
                return String(localized: LocalizedStringResource("\(amount) credits balance", locale: locale, bundle: .core, comment: "Credits left"))
            }
        )
    }

    private static func extraUsageLabel(_ period: String?, locale: Locale) -> String {
        guard let period, !period.isEmpty, period != extraUsagePeriod else {
            return String(localized: LocalizedStringResource("Extra usage", locale: locale, bundle: .core))
        }
        return DisplayText.isolated(period, locale: locale)
    }

    private static func spent(_ used: String, of limit: String?, locale: Locale) -> String {
        guard let limit else {
            return String(localized: LocalizedStringResource("\(used) used", locale: locale, bundle: .core, comment: "An amount of money"))
        }
        return String(localized: LocalizedStringResource("\(used) of \(limit) used", locale: locale, bundle: .core, comment: "Two amounts of money"))
    }

    private static func creditsUsed(_ used: String, of limit: String?, locale: Locale) -> String {
        guard let limit else {
            return String(localized: LocalizedStringResource("\(used) credits used", locale: locale, bundle: .core, comment: "Number of credits"))
        }
        return String(localized: LocalizedStringResource("\(used) of \(limit) credits used", locale: locale, bundle: .core, comment: "Credits used, then the credit limit"))
    }

    private static func isCurrencyCode(_ code: String) -> Bool {
        code.utf8.count == 3 && code.utf8.allSatisfy { (65...90).contains($0) }
    }

    private static func number(_ value: Double, locale: Locale) -> String {
        value.formatted(
            FloatingPointFormatStyle<Double>(locale: DisplayLocale.numbers(for: locale))
                .grouping(.automatic)
                .precision(.fractionLength(0...2))
        )
    }
}
