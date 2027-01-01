import Foundation
import NisabCore

struct CostTabModel: Equatable {
    struct Line: Equatable {
        let label: String
        let value: String
        let detail: String?
    }

    struct ChartEntry: Identifiable, Equatable {
        let dayKey: String
        let provider: String
        let value: Double
        let label: String
        let formattedValue: String
        var id: String { "\(dayKey)|\(provider)" }
    }

    static let emptyMessage = String(localized: "No cost data yet. The Mac sends it every hour.", locale: DisplayLocale.current)
    let showsHistory: Bool
    let comparison: String?
    let headline: String
    let subtitle: String
    let overview: [Line]
    let shares: [Line]
    let providers: [ProviderShare]
    let models: [Line]
    let tokenTypes: [Line]
    let days: [Line]
    let chart: [ChartEntry]
    let chartDays: [String]
    let providerNames: [String]
    let dayLabels: [String: Line]
    let firstDate: String
    let lastDate: String
    let historyCaption: String?
    let banners: [String]
    let caption: String?
    let isEmpty: Bool
    let emptyMessage: String

    init(overview: CostOverview, measure: CostMeasure = .cost, staleMessage: String?, errorMessage: String?) {
        showsHistory = !overview.isToday
        comparison = Self.comparison(overview, measure: measure)
        isEmpty = overview.isEmpty
        banners = [errorMessage, staleMessage].compactMap { $0 }
        headline = Self.value(cost: overview.totalCost, tokens: overview.totalTokens, measure: measure)
        subtitle = Self.subtitle(overview, measure: measure)
        self.overview = Self.stats(overview, measure: measure)
        providers = overview.providers(orderedBy: measure)
        providerNames = providers.map { ProviderCardModel.title(for: $0.provider) }
        shares = providers.map {
            Line(label: ProviderCardModel.title(for: $0.provider), value: Self.value(cost: $0.cost, tokens: $0.tokens, measure: measure),
                 detail: CostFormatter.share(measure == .cost ? $0.share : $0.tokenShare))
        }
        models = overview.models(orderedBy: measure).prefix(6).map {
            Line(label: DisplayText.isolated($0.modelName), value: Self.value(cost: $0.cost, tokens: $0.tokens, measure: measure), detail: Self.mixDetail($0, measure: measure))
        }
        tokenTypes = Self.types(overview.tokenTypes)
        let labels = Self.dateLabels(overview.dayKeys)
        days = overview.dailyTotals.map {
            Line(label: labels[$0.dayKey] ?? $0.dayKey, value: Self.value(cost: $0.cost, tokens: $0.tokens, measure: measure), detail: nil)
        }
        dayLabels = Dictionary(uniqueKeysWithValues: zip(overview.dailyTotals.map(\.dayKey), days))
        chartDays = overview.dayKeys
        firstDate = chartDays.first.flatMap { labels[$0] } ?? ""
        lastDate = chartDays.last.flatMap { labels[$0] } ?? ""
        chart = Self.chartEntries(overview, measure: measure, labels: labels)
        historyCaption = overview.hasShortHistory ? overview.firstDataDay.map(Self.historyStart) : nil
        let notes = Self.notes(overview, measure: measure)
        caption = notes.isEmpty ? nil : DisplayText.joined(notes, .dot)
        emptyMessage = Self.emptyMessage(overview, notes: DisplayText.joined(notes, .dot))
    }

    var columnEnds: (top: Set<String>, bottom: Set<String>) {
        let columns = Dictionary(grouping: chart.filter { $0.value > 0 }, by: \.dayKey).values
        return (Set(columns.compactMap(\.last?.id)), Set(columns.compactMap(\.first?.id)))
    }

    func visibleDays(showAll: Bool) -> [Line] { showAll ? days : Array(days.prefix(7)) }

    private static func subtitle(_ overview: CostOverview, measure: CostMeasure) -> String {
        let description = measure == .cost
            ? String(localized: "Estimated at API prices", locale: DisplayLocale.current)
            : String(localized: "Tokens processed", locale: DisplayLocale.current)
        let period = overview.isToday
            ? String(localized: "cost.period.today", defaultValue: "Today", locale: DisplayLocale.current, comment: "The period under the total")
            : String(localized: "cost.period.days", defaultValue: "\(overview.dayKeys.count) days", locale: DisplayLocale.current, comment: "The period under the total")
        return DisplayText.joined([description, period], .dot)
    }

    private static func emptyMessage(_ overview: CostOverview, notes: String) -> String {
        if overview.isToday { return String(localized: "No cost for today yet", locale: DisplayLocale.current) }
        guard overview.excludedProviderCount > 0 else { return emptyMessage }
        return String(localized: "No cost data in USD. \(notes).", locale: DisplayLocale.current, comment: "Ends with notes about the missing data")
    }

    private static func comparison(_ overview: CostOverview, measure: CostMeasure) -> String? {
        guard let yesterday = overview.yesterday, !overview.isEmpty else { return nil }
        let delta = measure == .cost ? overview.totalCost - yesterday.cost : Double(overview.totalTokens - yesterday.tokens)
        guard delta != 0 else { return String(localized: "Same as yesterday", locale: DisplayLocale.current) }
        return measure == .cost
            ? costComparison(CostFormatter.currency(abs(delta)), isMore: delta > 0)
            : tokenComparison(CostFormatter.tokens(Int(abs(delta))), isMore: delta > 0)
    }

    private static func historyStart(_ day: String) -> String {
        String(localized: "History starts \(dateLabel(day))", locale: DisplayLocale.current, comment: "The first day with cost data")
    }

    private static func costComparison(_ amount: String, isMore: Bool) -> String {
        let locale = DisplayLocale.current
        return isMore
            ? String(localized: "cost.comparison.more", defaultValue: "+\(amount) vs yesterday", locale: locale, comment: "Money spent today above yesterday, such as $2.00")
            : String(localized: "cost.comparison.less", defaultValue: "−\(amount) vs yesterday", locale: locale, comment: "Money spent today below yesterday, such as $2.00")
    }

    private static func tokenComparison(_ amount: String, isMore: Bool) -> String {
        let locale = DisplayLocale.current
        return isMore
            ? String(localized: "tokens.comparison.more", defaultValue: "+\(amount) tokens vs yesterday", locale: locale, comment: "Tokens used today above yesterday, such as 1.2M")
            : String(localized: "tokens.comparison.less", defaultValue: "−\(amount) tokens vs yesterday", locale: locale, comment: "Tokens used today below yesterday, such as 1.2M")
    }

    private static func value(cost: Double, tokens: Int, measure: CostMeasure) -> String {
        measure == .cost ? CostFormatter.currency(cost) : CostFormatter.tokens(tokens)
    }

    private static func stats(_ overview: CostOverview, measure: CostMeasure) -> [Line] {
        let today = measure == .cost ? overview.todayCost.map { CostFormatter.currency($0) } : overview.todayTokens.map { CostFormatter.tokens($0) }
        let driver = overview.topDriver(for: measure)
        let total = overview.dayKeys.count
        return [
            Line(
                label: String(localized: "cost.today", defaultValue: "Today", locale: DisplayLocale.current, comment: "Heading above the spend of today"),
                value: today ?? "—",
                detail: nil
            ),
            Line(
                label: String(localized: "Top driver", locale: DisplayLocale.current, comment: "The model that cost or used the most"),
                value: driver.map { DisplayText.isolated($0.modelName) } ?? "—",
                detail: driver.map { mixDetail($0, measure: measure) }
            ),
            Line(
                label: String(localized: "Active days", locale: DisplayLocale.current),
                value: String(localized: "cost.activeDays", defaultValue: "\(overview.activeDays) of \(total)", locale: DisplayLocale.current, comment: "Active days, then all days"),
                detail: nil
            )
        ]
    }

    private static func types(_ totals: TokenTypeTotals) -> [Line] {
        let pairs: [(String, Int?)] = [
            (String(localized: "Input", locale: DisplayLocale.current, comment: "A type of tokens"), totals.inputTokens),
            (String(localized: "Output", locale: DisplayLocale.current, comment: "A type of tokens"), totals.outputTokens),
            (String(localized: "Cache read", locale: DisplayLocale.current, comment: "A type of tokens"), totals.cacheReadTokens),
            (String(localized: "Cache write", locale: DisplayLocale.current, comment: "A type of tokens"), totals.cacheCreationTokens),
            (String(localized: "Reasoning", locale: DisplayLocale.current, comment: "A type of tokens"), totals.reasoningTokens)
        ]
        return pairs.compactMap { label, count in count.map { Line(label: label, value: CostFormatter.tokens($0), detail: nil) } }
    }

    private static func notes(_ overview: CostOverview, measure: CostMeasure) -> [String] {
        var notes: [String] = []
        if overview.hasUnpricedUsage, measure == .cost { notes.append(String(localized: "Some usage is unpriced", locale: DisplayLocale.current)) }
        if overview.hasIncompleteData { notes.append(String(localized: "Some totals are incomplete", locale: DisplayLocale.current)) }
        if overview.excludedProviderCount > 0 {
            notes.append(String(localized: "\(overview.excludedProviderCount) providers not in USD left out", locale: DisplayLocale.current))
        }
        return notes
    }

    private static func chartEntries(_ overview: CostOverview, measure: CostMeasure, labels: [String: String]) -> [ChartEntry] {
        let knownDays = Set(overview.dailyTotals.map(\.dayKey))
        return overview.daily.filter { knownDays.contains($0.dayKey) }.map {
            ChartEntry(dayKey: $0.dayKey, provider: ProviderCardModel.title(for: $0.provider),
                       value: measure == .cost ? $0.cost : Double($0.tokens), label: labels[$0.dayKey] ?? $0.dayKey,
                       formattedValue: value(cost: $0.cost, tokens: $0.tokens, measure: measure))
        }
    }

    static func dateLabel(_ key: String, timeZone: TimeZone = .gmt) -> String {
        dateLabels([key], timeZone: timeZone)[key] ?? key
    }

    private static func dateLabels(_ keys: [String], timeZone: TimeZone = .gmt) -> [String: String] {
        let calendar = CostCalendar(timeZone: timeZone)
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = timeZone
        formatter.locale = DisplayLocale.current
        formatter.setLocalizedDateFormatFromTemplate("MMMd")
        return Dictionary(uniqueKeysWithValues: keys.map { key in
            let label = calendar.interval(forDayKey: key).map { formatter.string(from: $0.start) } ?? key
            return (key, label)
        })
    }

    private static func mixDetail(_ entry: ModelMixEntry, measure: CostMeasure) -> String {
        let providers = DisplayText.joined(entry.providers.map(ProviderCardModel.title(for:)), .comma)
        return DisplayText.joined([providers, CostFormatter.share(measure == .cost ? entry.share : entry.tokenShare)], .dot)
    }
}
