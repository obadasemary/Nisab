import Foundation
import NisabCore
import Testing
@testable import Nisab

private final class CostTabBundleToken {}

@Suite struct CostTabModelTests {
    private let now = Date(timeIntervalSince1970: 1_794_859_200)
    private let capture = Date(timeIntervalSince1970: 1_794_852_000)
    private let utc = TimeZone(identifier: "UTC") ?? .gmt

    private func fixtureOverview() throws -> CostOverview {
        let bundle = Bundle(for: CostTabBundleToken.self)
        let url = try #require(bundle.url(forResource: "cost-synthetic-365", withExtension: "json"))
        let costs = try CodexBarCostDecoder.decode(Data(contentsOf: url))
        let histories = costs.filter { $0.provider != "pi" }.map { CostHistory(cost: $0, capturedAt: capture, timeZone: utc) }
        return CostOverview(histories: histories, now: now)
    }

    private func syntheticOverview(models: Int, unpriced: Bool = false, incomplete: Bool = false, currency: String = "USD") throws -> CostOverview {
        CostOverview(histories: try syntheticHistories(models: models, unpriced: unpriced, incomplete: incomplete, currency: currency), now: now)
    }

    private func syntheticHistories(models: Int, unpriced: Bool = false, incomplete: Bool = false, currency: String = "USD") throws -> [CostHistory] {
        let breakdowns = (0..<models).map { index -> String in
            let cost = unpriced && index == 0 ? "null" : "\(models - index)"
            return #"{"modelName":"model-\#(index)","cost":\#(cost),"totalTokens":1000}"#
        }.joined(separator: ",")
        let json = """
        [{"provider":"claude","source":"local","updatedAt":"2026-11-16T18:00:00Z","currencyCode":"\(currency)","historyDays":365,
        "historyCoverageIsEstablished":\(!incomplete),"sessionTokens":1000,"sessionCostUSD":1,"last30DaysTokens":1000,"last30DaysCostUSD":1,
        "daily":[{"date":"2026-11-16","totalCost":1,"totalTokens":1000,"modelBreakdowns":[\(breakdowns)]}]}]
        """
        let costs = try CodexBarCostDecoder.decode(Data(json.utf8))
        return costs.map { CostHistory(cost: $0, capturedAt: capture, timeZone: utc) }
    }

    private func model(_ overview: CostOverview, stale: String? = nil, error: String? = nil) -> CostTabModel {
        CostTabModel(overview: overview, staleMessage: stale, errorMessage: error)
    }

    @Test(.comparesWithEnglish) func overviewLines() throws {
        let tab = model(try fixtureOverview())
        #expect(tab.overview.map(\.label) == ["Today", "Top driver", "Active days"])
        #expect(tab.headline == "$307.50")
        #expect(tab.overview[1] == .init(label: "Top driver", value: "claude-opus-5-5", detail: "Claude · 78%"))
        #expect(tab.overview[2].value == "30 of 30")
        #expect(!tab.isEmpty)
    }

    @Test(.comparesWithEnglish) func todayIsDashWithoutTodayCost() throws {
        let overview = try fixtureOverview()
        let late = CostOverview(histories: [], now: now)
        #expect(late.todayCost == nil)
        let tab = model(late)
        #expect(tab.overview.first { $0.label == "Today" }?.value == "—")
        #expect(overview.todayCost != nil)
    }

    @Test(.comparesWithEnglish) func shareLines() throws {
        let tab = model(try fixtureOverview())
        #expect(tab.shares.first == .init(label: "Claude", value: "$300.00", detail: "98%"))
        #expect(tab.shares.count == 3)
    }

    @Test(.comparesWithEnglish) func modelLinesCapAtSix() throws {
        let tab = model(try syntheticOverview(models: 9))
        #expect(tab.models.count == 6)
        #expect(tab.models.first?.label == "model-0")
    }

    @Test func emptyOverviewIsEmpty() {
        let tab = model(CostOverview(histories: [], now: now))
        #expect(tab.isEmpty)
        #expect(tab.shares.isEmpty)
        #expect(tab.models.isEmpty)
        #expect(tab.caption == nil)
        #expect(tab.emptyMessage == CostTabModel.emptyMessage)
    }

    @Test(.comparesWithEnglish) func captionMentionsUnpriced() throws {
        let tab = model(try syntheticOverview(models: 2, unpriced: true))
        #expect(tab.caption == "Some usage is unpriced")
    }

    @Test func tokensDoNotShowUnpricedCaption() throws {
        let tab = CostTabModel(overview: try syntheticOverview(models: 2, unpriced: true), measure: .tokens, staleMessage: nil, errorMessage: nil)
        #expect(tab.caption == nil)
        let empty = CostTabModel(overview: CostOverview(histories: [], now: now), measure: .tokens, staleMessage: nil, errorMessage: nil)
        #expect(empty.overview.first?.value == "—")
    }

    @Test(.comparesWithEnglish) func captionJoinsEveryNote() throws {
        let tab = model(try syntheticOverview(models: 2, unpriced: true, incomplete: true))
        #expect(tab.caption == "Some usage is unpriced · Some totals are incomplete")
    }

    @Test(.comparesWithEnglish) func captionCountsExcludedProviders() throws {
        let tab = model(try syntheticOverview(models: 1, currency: "EUR"))
        #expect(tab.caption == "1 provider not in USD left out")
        #expect(tab.isEmpty)
        #expect(tab.emptyMessage == "No cost data in USD. 1 provider not in USD left out.")
    }

    @Test(.comparesWithEnglish) func providersLeftOutArePlural() throws {
        let euro = try syntheticHistories(models: 1, currency: "EUR")
        let one = model(CostOverview(histories: euro, now: now))
        let two = model(CostOverview(histories: euro + euro, now: now))
        #expect(one.caption == "1 provider not in USD left out")
        #expect(two.caption == "2 providers not in USD left out")
    }

    @Test func bannersShowErrorAboveStale() throws {
        let tab = model(try fixtureOverview(), stale: "Cost data from 6:00 PM", error: "Could not reach iCloud")
        #expect(tab.banners == ["Could not reach iCloud", "Cost data from 6:00 PM"])
        #expect(!tab.overview.isEmpty)
        #expect(model(try fixtureOverview()).banners.isEmpty)
    }
}
