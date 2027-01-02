import Foundation
import NisabCore
import Testing
@testable import Nisab

@MainActor
struct ResetCreditCalendarTests {
    @Test(.comparesWithEnglish) func demoCodexOffersCalendarEventWithoutPrivateDetails() throws {
        let now = Date()
        let demo = DemoData(now: now)
        let codex = try #require(demo.snapshot.providers.first { $0.provider == "codex" })
        let credits = ProviderCreditsDecoder.decode(demo.snapshot.usageJSON)["codex"]
        let model = ProviderDetailModel(codex, credits: credits, now: now)
        let line = try #require(model.credits.first { $0.label == CreditsCard.resetCreditsLabel })
        let event = try #require(ResetCreditCalendarEvent(line: line, providerName: model.header.title, now: now))
        #expect(event.title == "Codex reset credit expires")
        #expect(event.startDate.timeIntervalSince(now) > 3 * 86400)
        #expect(event.startDate.timeIntervalSince(now) < 5 * 86400)
        for privateText in ["Sample Mac", "Sample plan", "Sample workspace", "Sample account"] {
            #expect(!event.title.contains(privateText))
            #expect(!event.notes.contains(privateText))
        }
        #expect(event.endDate.timeIntervalSince(event.startDate) == 900)
        #expect(event.alertOffset == 0)
    }

    @Test(.comparesWithEnglish) func providerDetailRetainsStructuredExpiryAndExcludesIdentity() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let expiry = now.addingTimeInterval(3 * 86400)
        let json = Data("""
        [{"provider":"codex","resetCredits":{"available":2,"nextExpiresAt":"\(ISO8601DateFormatter().string(from: expiry))"},
        "usage":{"identity":{"accountEmail":"someone@example.test","accountOrganization":"Made Up Org","loginMethod":"Made Up Plan"},
        "details":[{"rows":[{"label":"LIMIT RESET CREDITS","value":"2 available","secondaryValue":"Expires tomorrow"}]}]}}]
        """.utf8)
        let usage = try #require(CodexBarUsageDecoder.decode(json).first)
        let model = ProviderDetailModel(usage, credits: ProviderCreditsDecoder.decode(json)["codex"], now: now)
        let line = try #require(model.credits.first)
        let event = try #require(ResetCreditCalendarEvent(line: line, providerName: model.header.title, now: now))
        #expect(event.title == "Codex reset credit expires")
        #expect(event.startDate == expiry.addingTimeInterval(-86400))
        for privateText in ["someone@example.test", "Made Up Org", "Made Up Plan"] {
            #expect(!event.title.contains(privateText))
            #expect(!event.notes.contains(privateText))
        }
    }
}
