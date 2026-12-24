import Foundation
import NisabCore

struct ProviderCostDetailModel: Equatable {
    struct Stat: Equatable {
        let label: String
        let value: String
        let detail: String?
    }

    struct WindowLine: Equatable {
        let label: String
        let range: String
        let value: String
    }

    private static let windowLimit = 4

    let stats: [Stat]
    let daily: [DailySpend]
    let windows: [WindowLine]
    let topModel: String?
    let notes: [String]
    let staleMessage: String?

    init?(history: CostHistory?, usage: ProviderUsage, staleMessage: String?, now: Date) {
        guard let history else { return nil }
        let summary = ProviderCostSummary(history, now: now)
        let code = summary.currencyCode
        let zone = history.calendar.timeZone

        let spends = usage.secondary.map { RecentWindows.estimate(history, window: $0, now: now) } ?? []

        var stats = [Stat(
            label: String(localized: "cost.today", defaultValue: "Today", locale: DisplayLocale.current, comment: "Heading above the spend of today"),
            value: summary.todayCost.map { CostFormatter.currency($0, code: code) } ?? "—",
            detail: summary.todayTokens.map { String(localized: "\(CostFormatter.tokens($0)) tokens", locale: DisplayLocale.current, comment: "A short count, such as 1.2M") }
        )]
        if let current = spends.first {
            stats.append(Stat(
                label: String(localized: "Current window", locale: DisplayLocale.current),
                value: CostFormatter.currency(current.cost, code: code),
                detail: String(localized: "est.", locale: DisplayLocale.current, comment: "Short for estimated")
            ))
        }
        stats.append(Stat(
            label: String(localized: "30d cost", locale: DisplayLocale.current, comment: "Cost of the last 30 days"),
            value: CostFormatter.currency(summary.windowCost, code: code),
            detail: nil
        ))
        stats.append(Stat(
            label: String(localized: "30d tokens", locale: DisplayLocale.current, comment: "Tokens of the last 30 days"),
            value: CostFormatter.tokens(summary.windowTokens),
            detail: nil
        ))
        self.stats = stats

        daily = summary.daily
        windows = spends.prefix(Self.windowLimit).map { spend in
            WindowLine(
                label: Self.windowLabel(spend.offset),
                range: "\(Self.dayText(spend.start, zone: zone)) – \(Self.dayText(spend.end, zone: zone))",
                value: CostFormatter.currency(spend.cost, code: code)
            )
        }
        topModel = summary.topModel.map { DisplayText.joined([$0.modelName, CostFormatter.currency($0.cost, code: code)], .dot) }

        var notes: [String] = []
        if summary.hasUnpricedUsage { notes.append(String(localized: "Some usage is unpriced", locale: DisplayLocale.current)) }
        if summary.hasIncompleteData { notes.append(String(localized: "Some totals are incomplete", locale: DisplayLocale.current)) }
        self.notes = notes
        self.staleMessage = staleMessage
    }

    private static func windowLabel(_ offset: Int) -> String {
        switch offset {
        case 0: String(localized: "cost.window.current", defaultValue: "Current", locale: DisplayLocale.current, comment: "The limit window in use now")
        case 1: String(localized: "cost.window.previous", defaultValue: "Previous", locale: DisplayLocale.current, comment: "The limit window before the current one")
        default: String(localized: "cost.window.ago", defaultValue: "\(offset) ago", locale: DisplayLocale.current, comment: "How many limit windows ago")
        }
    }

    private static func dayText(_ date: Date, zone: TimeZone) -> String {
        DisplayDate.text(date, .monthDay, timeZone: zone)
    }
}
