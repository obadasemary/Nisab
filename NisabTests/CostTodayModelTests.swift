import Foundation
import NisabCore
import Testing
@testable import Nisab

@Suite struct CostTodayModelTests {
    private let now = Date(timeIntervalSince1970: 1_794_859_200)

    private func model(
        today: Bool = true, yesterday: Bool = true, yesterdayCost: Double = 2,
        yesterdayTokens: Int = 2_000_000, measure: CostMeasure = .cost
    ) -> CostTabModel {
        var rows: [CostDay] = []
        if yesterday { rows.append(CostDay(date: "2026-11-15", totalTokens: yesterdayTokens, totalCost: yesterdayCost)) }
        if today { rows.append(CostDay(date: "2026-11-16", totalTokens: 800_000, totalCost: 5.2)) }
        let history = CostHistory(cost: ProviderCost(provider: "claude", daily: rows), capturedAt: now, timeZone: .gmt)
        let overview = CostOverview(histories: [history], now: now, days: 1, timeZone: .gmt)
        return CostTabModel(overview: overview, measure: measure, staleMessage: nil, errorMessage: nil)
    }

    @Test(.comparesWithEnglish) func todayHeadlineAndComparison() {
        let tab = model()
        #expect(!tab.isEmpty)
        #expect(tab.headline == "$5.20")
        #expect(tab.subtitle == "Estimated at API prices · Today")
        #expect(tab.comparison == "+$3.20 vs yesterday")
        #expect(!tab.showsHistory)
        #expect(tab.shares.first?.value == "$5.20")
    }

    @Test(.comparesWithEnglish) func tokenComparison() {
        let tab = model(measure: .tokens)
        #expect(tab.headline == "800.0K")
        #expect(tab.comparison == "−1.2M tokens vs yesterday")
    }

    @Test(.comparesWithEnglish) func lowerSpendComparison() {
        #expect(model(yesterdayCost: 8).comparison == "−$2.80 vs yesterday")
    }

    @Test(.comparesWithEnglish) func higherTokenComparison() {
        #expect(model(yesterdayTokens: 300_000, measure: .tokens).comparison == "+500.0K tokens vs yesterday")
    }

    @Test(.comparesWithEnglish) func yesterdayOnlyIsEmpty() {
        let tab = model(today: false)
        #expect(tab.isEmpty)
        #expect(tab.emptyMessage == "No cost for today yet")
        #expect(tab.comparison == nil)
    }

    @Test func missingYesterdayOmitsComparison() {
        #expect(model(yesterday: false).comparison == nil)
    }

    @Test(.comparesWithEnglish) func equalSpendSaysSame() {
        #expect(model(yesterdayCost: 5.2).comparison == "Same as yesterday")
    }
}
