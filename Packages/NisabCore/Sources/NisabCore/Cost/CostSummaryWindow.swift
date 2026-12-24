struct CostSummaryWindow {
    let daily: [DailySpend]
    let models: [ModelSpend]
    let hasUnpricedUsage: Bool
    let hasIncompleteData: Bool

    init(keys: [String], days: [String: CostDay], coverage: Bool?) {
        var unpriced = false
        var incomplete = coverage == false
        var modelTotals: [String: (cost: Double, tokens: Int)] = [:]
        var spends: [DailySpend] = []
        for key in keys {
            guard let day = days[key] else {
                spends.append(DailySpend(dayKey: key, cost: 0, tokens: 0))
                continue
            }
            let tokens = day.totalTokens ?? 0
            if day.totalCost == nil && day.totalTokens != 0 { unpriced = true }
            if (day.incompleteRequestCount ?? 0) > 0 { incomplete = true }
            for model in day.modelBreakdowns {
                if model.cost == nil && model.totalTokens != 0 { unpriced = true }
                if (model.incompleteRequestCount ?? 0) > 0 { incomplete = true }
                let current = modelTotals[model.modelName] ?? (0, 0)
                modelTotals[model.modelName] = (current.cost + (model.cost ?? 0), current.tokens + (model.totalTokens ?? 0))
            }
            spends.append(DailySpend(dayKey: key, cost: day.effectiveCost, tokens: tokens))
        }

        let sortedModels = modelTotals
            .map { ModelSpend(modelName: $0.key, cost: $0.value.cost, tokens: $0.value.tokens) }
            .sorted {
                if $0.cost != $1.cost { return $0.cost > $1.cost }
                if $0.tokens != $1.tokens { return $0.tokens > $1.tokens }
                return $0.modelName < $1.modelName
            }

        daily = spends
        models = sortedModels
        hasUnpricedUsage = unpriced
        hasIncompleteData = incomplete
    }
}
