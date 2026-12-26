import Foundation

public struct ShareSnapshot: Sendable, Equatable, Encodable {
    public struct Subscription: Sendable, Equatable, Encodable {
        public let providerKey: String
        public let name: String
        public let plan: String?
        public let tokens: Int?
        public let cost: Double?
        public let isPartial: Bool
        public let detail: String
    }

    public struct TopModel: Sendable, Equatable, Encodable {
        public let name: String
        public let providerNames: String
        public let tokens: Int
        public let cost: Double
        public let detail: String
    }

    public static let windowDays = ProviderCostSummary.windowDays
    public static let maxModels = 3

    public let rangeText: String
    public let previewTitle: String
    public let totalTokens: Int
    public let totalCost: Double
    public let isPartial: Bool
    public let subscriptions: [Subscription]
    public let topModels: [TopModel]
    public let hasHiddenModels: Bool
    public let dataThroughDay: String
    public let tokensText: String
    public let spendText: String
    public let subscriptionSummary: String
    public let modelsDetail: String
    public let modelsEmptyText: String
    public let dataThroughText: String

    public static func make(
        snapshot: UsageSnapshot?, histories: [CostHistory], now: Date, days: Int = windowDays, locale: Locale = DisplayLocale.current
    ) -> ShareSnapshot? {
        let overview = CostOverview(histories: histories, now: now, days: days)
        let range = ShareRange(overview: overview, days: days)
        return make(snapshot: snapshot, histories: histories, now: now, overview: overview, range: range, locale: locale)
    }

    static func make(
        snapshot: UsageSnapshot?, histories: [CostHistory], now: Date, overview: CostOverview, range: ShareRange, locale: Locale
    ) -> ShareSnapshot? {
        guard !overview.isEmpty, let windowEnd = overview.dayKeys.last else { return nil }
        let usages = snapshot?.providers ?? []
        let identities = usages.compactMap(\.identity)
        let rows = subscriptions(
            usages: usages,
            identities: identities,
            histories: histories,
            overview: overview,
            now: now,
            windowEnd: windowEnd,
            locale: locale
        )
        let isPartial = overview.hasUnpricedUsage
            || overview.hasIncompleteData
            || overview.excludedProviderCount > 0
            || rows.contains(where: \.isPartial)
        let models = topModels(overview.models, identities: identities, locale: locale)
        let prefix = isPartial ? "~" : ""
        return ShareSnapshot(
            rangeText: range.text(locale: locale),
            previewTitle: range.previewTitle(locale: locale),
            totalTokens: overview.totalTokens,
            totalCost: overview.totalCost,
            isPartial: isPartial,
            subscriptions: rows,
            topModels: models.kept,
            hasHiddenModels: models.hidden,
            dataThroughDay: windowEnd,
            tokensText: DisplayText.isolated(prefix + CostFormatter.tokens(overview.totalTokens, locale: locale), locale: locale),
            spendText: DisplayText.isolated(prefix + CostFormatter.currency(overview.totalCost, locale: locale), locale: locale),
            subscriptionSummary: String(localized: LocalizedStringResource("\(rows.count) subscriptions", locale: locale, bundle: .core, comment: "Number of AI plans in the image")),
            modelsDetail: modelsDetail(count: models.kept.count, hidden: models.hidden, locale: locale),
            modelsEmptyText: models.kept.isEmpty && models.hidden
                ? String(localized: LocalizedStringResource("Model names hidden", locale: locale, bundle: .core))
                : range.emptyModelsText(locale: locale),
            dataThroughText: ShareRange.dateText(windowEnd, .monthDayYear, locale: locale)
        )
    }

    private static func subscriptions(
        usages: [ProviderUsage],
        identities: [Identity],
        histories: [CostHistory],
        overview: CostOverview,
        now: Date,
        windowEnd: String,
        locale: Locale
    ) -> [Subscription] {
        var ids: [String] = []
        for id in usages.map(\.provider) + histories.map(\.provider) where !ids.contains(id) {
            ids.append(id)
        }
        return ids
            .map { id in
                let loginMethod = usages.first { $0.provider == id }?.identity?.loginMethod
                return subscription(
                    id: id,
                    plan: displayPlan(ShareSanitizer.plan(loginMethod, identities: identities), name: ShareSanitizer.providerName(id)),
                    history: histories.first { $0.provider == id },
                    overview: overview,
                    now: now,
                    windowEnd: windowEnd,
                    locale: locale
                )
            }
            .sorted(by: precedes)
    }

    private static func subscription(
        id: String,
        plan: String?,
        history: CostHistory?,
        overview: CostOverview,
        now: Date,
        windowEnd: String,
        locale: Locale
    ) -> Subscription {
        let key = ShareSanitizer.providerKey(id)
        let name = ShareSanitizer.providerName(id)
        func empty(_ detail: String) -> Subscription {
            Subscription(providerKey: key, name: name, plan: plan, tokens: nil, cost: nil, isPartial: false, detail: detail)
        }
        let noCostData = String(localized: LocalizedStringResource("No cost data", locale: locale, bundle: .core))
        guard let history else { return empty(noCostData) }
        guard history.isUSD else {
            return empty(String(localized: LocalizedStringResource("Not in USD", locale: locale, bundle: .core)))
        }
        guard let share = overview.providers.first(where: { $0.provider == id }) else { return empty(noCostData) }
        let figures = ProviderCostSummary(history, now: now, windowEnd: windowEnd, days: overview.dayKeys.count)
        let isStale = history.anchorDay < windowEnd
        let isPartial = figures.hasUnpricedUsage || figures.hasIncompleteData || isStale
        let tokens = "\(isStale ? "~" : "")\(CostFormatter.tokens(share.tokens, locale: locale))"
        let cost = "\(isPartial ? "~" : "")\(CostFormatter.currency(share.cost, locale: locale))"
        let detail = DisplayText.joined([tokens, cost], .dot, locale: locale)
        return Subscription(providerKey: key, name: name, plan: plan, tokens: share.tokens, cost: share.cost, isPartial: isPartial, detail: detail)
    }

    private static func displayPlan(_ plan: String?, name: String) -> String? {
        guard let plan else { return nil }
        if plan.caseInsensitiveCompare(name) == .orderedSame { return nil }
        guard let range = plan.range(of: name + " ", options: [.anchored, .caseInsensitive]) else { return plan }
        let rest = plan[range.upperBound...].trimmingCharacters(in: CharacterSet.whitespaces.union(.punctuationCharacters))
        return rest.isEmpty ? nil : rest
    }

    private static func precedes(_ lhs: Subscription, _ rhs: Subscription) -> Bool {
        switch (lhs.cost, rhs.cost) {
        case let (left?, right?) where left != right: return left > right
        case (.some, nil): return true
        case (nil, .some): return false
        default: break
        }
        let leftTokens = lhs.tokens ?? 0
        let rightTokens = rhs.tokens ?? 0
        if leftTokens != rightTokens { return leftTokens > rightTokens }
        return lhs.name < rhs.name
    }

    private static func topModels(_ models: [ModelMixEntry], identities: [Identity], locale: Locale) -> (kept: [TopModel], hidden: Bool) {
        var kept: [TopModel] = []
        var hidden = false
        for entry in models where entry.cost > 0 {
            guard kept.count < maxModels else { break }
            guard let name = ShareSanitizer.model(entry.modelName, identities: identities) else {
                hidden = true
                continue
            }
            kept.append(TopModel(
                name: name,
                providerNames: DisplayText.joined(entry.providers.map(ShareSanitizer.providerName), .comma, locale: locale),
                tokens: entry.tokens,
                cost: entry.cost,
                detail: DisplayText.isolated(CostFormatter.currency(entry.cost, locale: locale), locale: locale)
            ))
        }
        return (kept, hidden)
    }

    private static func modelsDetail(count: Int, hidden: Bool, locale: Locale) -> String {
        if hidden { return String(localized: LocalizedStringResource("Partial", locale: locale, bundle: .core, comment: "Some model names are left out")) }
        guard count > 0 else { return String(localized: LocalizedStringResource("None priced", locale: locale, bundle: .core, comment: "No model has a known price")) }
        return String(localized: LocalizedStringResource("Top \(count) by spend", locale: locale, bundle: .core, comment: "Number of models listed, most expensive first"))
    }
}
