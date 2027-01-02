import Foundation
import NisabCore
import Testing
@testable import Nisab

private final class BundleToken {}

@MainActor
struct ProviderCardModelTests {
    private let now = Date(timeIntervalSince1970: 1_793_000_000)

    private func fixtureProviders() throws -> [ProviderUsage] {
        let bundle = Bundle(for: BundleToken.self)
        let url = try #require(bundle.url(forResource: "usage-2026-10-28", withExtension: "json"))
        return try CodexBarUsageDecoder.decode(Data(contentsOf: url))
    }

    private func model(for provider: String) throws -> ProviderCardModel {
        let usage = try #require(try fixtureProviders().first { $0.provider == provider })
        return ProviderCardModel(usage, now: now)
    }

    @Test(.comparesWithEnglish) func claudeCardHasThreeRowsAndDeficitPace() throws {
        let card = try model(for: "claude")
        #expect(card.rows.map(\.label) == ["Session", "Weekly", "Fable only"])
        #expect(card.pace?.tone == .deficit)
        #expect(card.plan == "Claude Max 5x")
        #expect(card.failure == nil)
    }

    private func antigravity() throws -> ProviderUsage {
        let json = Data(#"""
        [{"provider":"antigravity","rateWindowLabels":{"primary":"Gemini Models","secondary":"Claude"},
          "usage":{"primary":{"usedPercent":40,"windowMinutes":10080},"secondary":{"usedPercent":0,"windowMinutes":300},
                   "extraRateWindows":[
                     {"id":"antigravity-quota-summary-gemini-5h","title":"Gemini 5-hour","window":{"usedPercent":85,"windowMinutes":300}},
                     {"id":"antigravity-quota-summary-gemini-weekly","title":"Gemini weekly","window":{"usedPercent":40,"windowMinutes":10080}}]}}]
        """#.utf8)
        return try #require(try CodexBarUsageDecoder.decode(json).first)
    }

    @Test func antigravityCardAndDetailShowEachLimitOnce() throws {
        let usage = try antigravity()
        #expect(ProviderCardModel(usage, now: now).rows.map(\.label) == ["Gemini 5-hour", "Gemini weekly"])
        #expect(ProviderDetailModel(usage, now: now).windows.map(\.label) == ["Gemini 5-hour", "Gemini weekly"])
    }

    @Test func antigravityHasItsOwnAccent() {
        #expect(ProviderStyle.accent("antigravity") != ProviderStyle.accent("unknown"))
    }

    @Test(.comparesWithEnglish) func cursorCardHasSingleTotalRow() throws {
        let card = try model(for: "cursor")
        #expect(card.rows.count == 1)
        #expect(card.rows[0].label == "Total")
        #expect(card.rows[0].usedPercent == 3.8)
        #expect(card.pace?.tone == .reserve)
    }

    @Test(.comparesWithEnglish) func cardPaceFallsBackToPrimaryPace() throws {
        let json = Data(#"""
        [{"provider":"claude",
          "usage":{"primary":{"usedPercent":30,"resetsAt":"2026-11-10T13:10:00Z","windowMinutes":300},
                   "secondary":{"usedPercent":22,"resetsAt":"2026-11-14T10:00:00Z","windowMinutes":10080}},
          "pace":{"primary":{"deltaPercent":-15,"expectedUsedPercent":45,"willLastToReset":true,"stage":"farBehind","summary":""}}}]
        """#.utf8)
        let usage = try #require(try CodexBarUsageDecoder.decode(json).first)
        let card = ProviderCardModel(usage, now: now)
        #expect(card.rows.count == 2)
        #expect(card.pace == PaceText(headline: "15% in reserve", detail: "lasts until reset", tone: .reserve))
    }

    @Test(.comparesWithEnglish) func cardPacePrefersSecondaryPace() throws {
        let card = try model(for: "claude")
        #expect(card.pace?.headline == "13% in deficit")
    }

    @Test(.comparesWithEnglish) func windowWithoutResetHasNoCountdown() throws {
        let json = Data(#"[{"provider":"cursor","usage":{"primary":{"usedPercent":40}}}]"#.utf8)
        let usage = try #require(try CodexBarUsageDecoder.decode(json).first)
        let card = ProviderCardModel(usage, now: now)
        #expect(card.rows == [WindowRow(label: "Session", usedPercent: 40, countdown: nil)])
        let detail = ProviderDetailModel(usage, now: now)
        #expect(detail.windows.map(\.countdown) == [nil])
    }

    @Test(.comparesWithEnglish) func failedCardWithoutRememberedReadingShowsMessageAndDetails() throws {
        let json = Data(#"[{"provider":"claude","error":"Cookie expired"}]"#.utf8)
        let usage = try #require(try CodexBarUsageDecoder.decode(json).first)
        let card = ProviderCardModel(usage, now: now)
        #expect(card.rows.isEmpty)
        #expect(card.pace == nil)
        #expect(card.failure == .init(message: "Sign in to Claude on your Mac", details: "Cookie expired", lastUpdated: nil))
    }

    @Test(.comparesWithEnglish) func failedCardKeepsUnexpiredRowsAndPaceFromRememberedReading() throws {
        let now = try #require(ISO8601DateFormatter().date(from: "2026-11-10T12:00:00Z"))
        let json = Data(#"""
        [{"provider":"claude","error":"Cookie expired"},
         {"provider":"claude",
          "usage":{"identity":{"loginMethod":"Claude Max 5x"},
                   "primary":{"usedPercent":30,"resetsAt":"2026-11-10T11:00:00Z"},
                   "secondary":{"usedPercent":22,"resetsAt":"2026-11-14T10:00:00Z"},
                   "extraRateWindows":[{"id":"expired","title":"Expired","window":{"usedPercent":5,"resetsAt":"2026-11-10T11:00:00Z"}},
                                       {"id":"total","title":"Total","window":{"usedPercent":6}}]},
          "pace":{"primary":{"deltaPercent":12,"expectedUsedPercent":18,"willLastToReset":false,"stage":"ahead","summary":""},
                  "secondary":{"deltaPercent":-15,"expectedUsedPercent":37,"willLastToReset":true,"stage":"farBehind","summary":""}}}]
        """#.utf8)
        let usages = try CodexBarUsageDecoder.decode(json)
        let observedAt = max(now.addingTimeInterval(-600), Calendar.current.startOfDay(for: now))
        let card = ProviderCardModel(usages[0], remembered: ProviderReading(usage: usages[1], observedAt: observedAt), now: now)

        #expect(card.rows.map(\.label) == ["Weekly", "Total"])
        #expect(card.rows.map(\.usedPercent) == [22, 6])
        #expect(card.pace == PaceText(headline: "15% in reserve", detail: "lasts until reset", tone: .reserve))
        #expect(card.failure?.lastUpdated == "Last updated \(observedAt.formatted(.dateTime.hour().minute()))")
        #expect(card.failure?.message == "Sign in to Claude on your Mac")
        #expect(card.failure?.details == "Cookie expired")
        #expect(card.plan == "Claude Max 5x")

        let nextWeek = now.addingTimeInterval(7 * 86_400)
        let olderCard = ProviderCardModel(usages[0], remembered: ProviderReading(usage: usages[1], observedAt: observedAt), now: nextWeek)
        let day = observedAt.formatted(.dateTime.month(.abbreviated).day())
        let time = observedAt.formatted(.dateTime.hour().minute())
        #expect(olderCard.failure?.lastUpdated == "Last updated \(day) at \(time)")
        #expect(olderCard.rows.map(\.label) == ["Total"])
        #expect(olderCard.pace == nil)
    }
}
