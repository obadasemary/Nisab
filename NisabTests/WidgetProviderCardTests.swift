import Foundation
import NisabCore
import Testing
@testable import Nisab

@Suite struct WidgetProviderCardTests {
    typealias Amount = WidgetProviderCard.Amount

    @Test func detailsDropExtraLimitsThenPaceThenResetsThenTheSecondLimit() {
        let shared = [
            Amount(limits: 2, showsPace: true, showsCountdown: true),
            Amount(limits: 2, showsPace: false, showsCountdown: true),
            Amount(limits: 2, showsPace: false, showsCountdown: false),
            Amount(limits: 1, showsPace: false, showsCountdown: false),
            Amount(limits: 0, showsPace: false, showsCountdown: false)
        ]
        #expect(Amount.detailed(limitCount: 1) == shared)
        #expect(Amount.detailed(limitCount: 2) == shared)
        #expect(Amount.detailed(limitCount: 5) == [5, 4, 3].map { Amount(limits: $0, showsPace: true, showsCountdown: true) } + shared)
    }

    @Test func theAmountsCanBeSavedWithTheWidget() {
        #expect(Amount.self is any Encodable.Type)
    }

    @Test func voiceOverReadsThePaceAfterTheLimits() throws {
        let provider = try #require(try content(isDetailed: true).providers.first)
        #expect(provider.spokenUsage(isHidden: false, locale: Locale(identifier: "en_US"))
            == "Session 32% used, Extra 10% used, 7% in deficit")
        let plain = try #require(try content(isDetailed: false).providers.first)
        #expect(plain.spokenUsage(isHidden: false, locale: Locale(identifier: "en_US")) == "Session 32% used")
    }

    @Test func voiceOverHidesThePaceWithTheNumbers() throws {
        let provider = try #require(try content(isDetailed: true).providers.first)
        #expect(provider.spokenUsage(isHidden: true, locale: Locale(identifier: "en_US")) == "Usage hidden")
    }

    private func content(isDetailed: Bool) throws -> WidgetContent {
        let snapshot = try UsageSnapshot(generatedAt: WidgetTestData.now, cliVersion: "test", macName: "Example", usageJSON: Data("""
        [{"provider":"claude","pace":{"primary":{"deltaPercent":7,"expectedUsedPercent":25,"etaSeconds":7200,"willLastToReset":false,"stage":"ahead","summary":""}},
        "usage":{"primary":{"usedPercent":32},"extraRateWindows":[{"id":"extra","title":"Extra","window":{"usedPercent":10}}]}}]
        """.utf8))
        return WidgetContent(snapshot: snapshot, isDetailed: isDetailed, now: WidgetTestData.now, locale: Locale(identifier: "en_US"))
    }
}
