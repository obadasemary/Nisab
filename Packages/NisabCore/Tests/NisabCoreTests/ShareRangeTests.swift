import Foundation
import Testing
@testable import NisabCore

@Suite struct ShareRangeTests {
    private let now = CostRangeTests.now

    @Test(arguments: [false, true])
    func availabilityAtNinetyDayBoundary(older: Bool) throws {
        let keys = CostCalendar(timeZone: .gmt).dayKeys(endingAt: "2026-11-16", count: 91)
        let history = CostRangeTests.history(rows: [CostDay(date: keys[older ? 0 : 1])])
        let ranges = CostRange.available(histories: [history])
        #expect(ranges == (older ? [.today, .week, .month, .quarter, .halfYear] : [.today, .week, .month, .quarter]))
        #expect(CostRange.halfYear.effective(histories: [history]) == (older ? .halfYear : .quarter))
        for range in ranges { #expect(range.effective(histories: [history]) == range) }
    }

    @Test func availabilityIgnoresForeignCurrencyAndEmptyHistories() {
        let excluded = CostHistory(cost: ProviderCost(provider: "eur", currencyCode: "EUR", daily: [CostDay(date: "2020-01-01")]),
                                   capturedAt: now, timeZone: .gmt)
        let recent = CostRangeTests.history(rows: [CostDay(date: "2026-11-16")])
        for histories in [[], [excluded], [recent, excluded]] {
            #expect(CostRange.available(histories: histories) == [.today, .week, .month, .quarter])
            #expect(CostRange.halfYear.effective(histories: histories) == .quarter)
        }
    }

    @Test(arguments: CostRange.allCases.filter { $0 != .today })
    func shareFiguresFollowWindow(range: CostRange) throws {
        let keys = CostCalendar(timeZone: .gmt).dayKeys(endingAt: "2026-11-16", count: 181)
        let rows = keys.map {
            CostDay(date: $0, totalTokens: 100, totalCost: 2,
                    modelBreakdowns: [ModelCost(modelName: "claude-opus-5-5", cost: 2, totalTokens: 100)])
        }
        let history = CostRangeTests.history("claude", rows: rows)
        let share = try #require(ShareSnapshot.make(snapshot: nil, histories: [history], now: now, days: range.days))
        #expect(share.totalCost == Double(range.days * 2))
        #expect(share.totalTokens == range.days * 100)
        #expect(share.subscriptions.first?.cost == share.totalCost)
        #expect(share.subscriptions.first?.tokens == share.totalTokens)
        #expect(share.topModels.first?.cost == share.totalCost)
        #expect(share.topModels.first?.tokens == share.totalTokens)
        #expect(share.rangeText == "\(range.days) days")
        #expect(share.previewTitle == "AI usage · last \(range.days) days")
        #expect(share.modelsEmptyText == "No priced model usage in the last \(range.days) days")
        #expect(ShareSnapshot.make(snapshot: nil, histories: [history], now: now)
                == ShareSnapshot.make(snapshot: nil, histories: [history], now: now, days: 30))
    }

    @Test func subscriptionPartialFlagUsesSelectedWindow() throws {
        let keys = CostCalendar(timeZone: .gmt).dayKeys(endingAt: "2026-11-16", count: 180)
        let rows = keys.enumerated().map { index, key in
            CostDay(date: key, totalTokens: 100, totalCost: index == 140 ? nil : 1)
        }
        let history = CostRangeTests.history("claude", rows: rows)
        let month = try #require(ShareSnapshot.make(snapshot: nil, histories: [history], now: now, days: 30))
        let quarter = try #require(ShareSnapshot.make(snapshot: nil, histories: [history], now: now, days: 90))
        #expect(month.subscriptions.first?.isPartial == false)
        #expect(quarter.subscriptions.first?.isPartial == true)
    }

    @Test func shortHistoryUsesFirstSyncedDate() throws {
        let keys = CostCalendar(timeZone: .gmt).dayKeys(endingAt: "2026-11-16", count: 40)
        let history = CostRangeTests.history(rows: keys.map { CostDay(date: $0, totalTokens: 0, totalCost: 0) })
        let share = try #require(ShareSnapshot.make(snapshot: nil, histories: [history], now: now, days: 90))
        #expect(share.rangeText == "Since Oct 8")
        #expect(share.previewTitle == "AI usage · Since Oct 8")
        #expect(share.modelsEmptyText == "No priced model usage since Oct 8")
    }

    @Test(arguments: [
        (ShareRange.today, "Today", "AI usage · Today", "No priced model usage today"),
        (.days(30), "30 days", "AI usage · last 30 days", "No priced model usage in the last 30 days"),
        (.since(dayKey: "2026-10-08"), "Since Oct 8", "AI usage · Since Oct 8", "No priced model usage since Oct 8"),
    ])
    func textForEveryRange(_ range: ShareRange, _ text: String, _ preview: String, _ empty: String) {
        let english = Locale(identifier: "en_US")
        #expect(range.text(locale: english) == text)
        #expect(range.previewTitle(locale: english) == preview)
        #expect(range.emptyModelsText(locale: english) == empty)
    }

    @Test func oneSubscriptionIsSingular() throws {
        let rows = [CostDay(date: "2026-11-16", totalTokens: 100, totalCost: 5)]
        let one = [CostRangeTests.history("claude", rows: rows)]
        let two = one + [CostRangeTests.history("codex", rows: rows)]
        #expect(ShareSnapshot.make(snapshot: nil, histories: one, now: now)?.subscriptionSummary == "1 subscription")
        #expect(ShareSnapshot.make(snapshot: nil, histories: two, now: now)?.subscriptionSummary == "2 subscriptions")
    }
}
