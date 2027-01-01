import Foundation
import NisabCore
import Testing
@testable import Nisab

@Suite struct CostRangePresentationTests {
    private let now = Date(timeIntervalSince1970: 1_794_859_200)

    private func overview(range: CostRange, types: Bool = false) -> CostOverview {
        let keys = CostCalendar(timeZone: .gmt).dayKeys(endingAt: "2026-11-16", count: 200)
        let histories = ["claude", "codex"].enumerated().map { index, provider in
            let rows = keys.map {
                CostDay(date: $0, inputTokens: types ? 10 : nil, cacheReadTokens: types ? 0 : nil,
                        totalTokens: index == 0 ? 10 : 100, totalCost: index == 0 ? 2 : 1,
                        modelBreakdowns: [ModelCost(modelName: provider, cost: index == 0 ? 2 : 1, totalTokens: index == 0 ? 10 : 100)])
            }
            let cost = ProviderCost(provider: provider, sessionTokens: 100, daily: rows)
            return CostHistory(cost: cost, capturedAt: now, timeZone: .gmt)
        }
        return CostOverview(histories: histories, now: now, days: range.days)
    }

    @Test(.comparesWithEnglish, arguments: CostRange.allCases.filter { $0 != .today }, CostMeasure.allCases)
    func windowText(range: CostRange, measure: CostMeasure) {
        let overview = overview(range: range)
        let tab = CostTabModel(overview: overview, measure: measure, staleMessage: nil, errorMessage: nil)
        let description = measure == .cost ? "Estimated at API prices" : "Tokens processed"
        #expect(tab.subtitle == "\(description) · \(range.days) days")
        #expect(tab.headline == (measure == .cost ? CostFormatter.currency(Double(range.days * 3)) : CostFormatter.tokens(range.days * 110)))
        #expect(tab.overview.last?.value == "\(range.days) of \(range.days)")
        #expect(tab.days.count == range.days)
        #expect(tab.chart.count == range.days * 2)
        #expect(tab.visibleDays(showAll: false).count == 7)
        #expect(tab.visibleDays(showAll: true).count == range.days)
        #expect(tab.days.first?.label == CostTabModel.dateLabel("2026-11-16"))
    }

    @Test(.comparesWithEnglish) func tokenOrderingAndShares() {
        let tab = CostTabModel(overview: overview(range: .week), measure: .tokens, staleMessage: nil, errorMessage: nil)
        #expect(tab.providers.first?.provider == "codex")
        #expect(tab.shares.first?.value == CostFormatter.tokens(700))
        #expect(tab.shares.first?.detail == "91%")
        #expect(tab.models.first?.label == "codex")
        #expect(tab.models.first?.detail == "Codex · 91%")
        #expect(tab.overview[1].value == "codex")
        #expect(tab.overview[0].value == "200")
    }

    @Test(.comparesWithEnglish) func missingTokenTypes() {
        let missing = CostTabModel(overview: overview(range: .month), staleMessage: nil, errorMessage: nil)
        #expect(missing.tokenTypes.isEmpty)
        let partial = CostTabModel(overview: overview(range: .week, types: true), staleMessage: nil, errorMessage: nil)
        #expect(partial.tokenTypes.map(\.label) == ["Input", "Cache read"])
        #expect(partial.tokenTypes.map(\.value) == ["140", "0"])
    }

    @Test(.comparesWithEnglish, arguments: ["America/Los_Angeles", "Asia/Tokyo"])
    func shortHistoryAndDates(zoneID: String) throws {
        let zone = try #require(TimeZone(identifier: zoneID))
        let date = try #require(CostCalendar(timeZone: zone).interval(forDayKey: "2026-11-16")?.start)
        let history = CostHistory(cost: ProviderCost(provider: "claude", daily: [CostDay(date: "2026-11-16", totalTokens: 10)]),
                                  capturedAt: date, timeZone: zone)
        let tab = CostTabModel(overview: CostOverview(histories: [history], now: date), staleMessage: nil, errorMessage: nil)
        let label = CostTabModel.dateLabel("2026-11-16", timeZone: zone)
        #expect(label == CostTabModel.dateLabel("2026-11-16"))
        #expect(tab.historyCaption == "History starts \(label)")
        #expect(tab.days.first?.label == label)
        #expect(tab.firstDate == CostTabModel.dateLabel("2026-10-18"))
        #expect(tab.lastDate == label)
        #expect(tab.chartDays.count == 30)
        #expect(tab.chart.count == 1)
        #expect(tab.chart.first?.label == label)
        #expect(tab.dayLabels["2026-11-16"]?.value == "$0.00")
    }

    @Test @MainActor func rememberedChoicesAndBadValues() throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = CostPreferences(defaults: defaults)
        #expect(preferences.range == .month)
        #expect(preferences.measure == .cost)
        preferences.range = .quarter
        preferences.measure = .tokens
        let restored = CostPreferences(defaults: defaults)
        #expect(restored.range == .quarter)
        #expect(restored.measure == .tokens)
        preferences.range = .today
        #expect(CostPreferences(defaults: defaults).range == .today)
        defaults.set(14, forKey: CostPreferences.rangeKey)
        defaults.set("invalid", forKey: CostPreferences.measureKey)
        let fallback = CostPreferences(defaults: defaults)
        #expect(fallback.range == .month)
        #expect(fallback.measure == .cost)
    }

    @Test @MainActor func unavailableChoiceIsKeptUntilHistoryReturns() throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = CostPreferences(defaults: defaults)
        preferences.range = .halfYear
        #expect(preferences.range.effective(histories: []) == .quarter)
        #expect(preferences.range == .halfYear)
        #expect(defaults.integer(forKey: CostPreferences.rangeKey) == 180)
        let history = CostHistory(cost: ProviderCost(provider: "claude", daily: [CostDay(date: "2026-01-01")]),
                                  capturedAt: now, timeZone: .gmt)
        #expect(preferences.range.effective(histories: [history]) == .halfYear)
        #expect(CostPreferences(defaults: defaults).range == .halfYear)
    }

}
