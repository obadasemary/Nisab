import Foundation
import NisabCore
import Testing
@testable import Nisab

private final class BundleToken {}

@MainActor
struct ProviderDetailModelTests {
    private let now = Date(timeIntervalSince1970: 1_793_000_000)

    private let utc = TimeZone(identifier: "UTC")!

    private func fixtureData() throws -> Data {
        let bundle = Bundle(for: BundleToken.self)
        let url = try #require(bundle.url(forResource: "usage-2026-10-28", withExtension: "json"))
        return try Data(contentsOf: url)
    }

    private func model(at index: Int, credits: ProviderCredits? = nil, now: Date? = nil) throws -> ProviderDetailModel {
        let providers = try CodexBarUsageDecoder.decode(fixtureData())
        return ProviderDetailModel(providers[index], credits: credits, now: now ?? self.now, timeZone: utc)
    }

    @Test(.comparesWithEnglish) func claudeDetailHasRenewalAndCloudCredits() throws {
        let credits = try #require(try ProviderCreditsDecoder.decode(fixtureData())["claude"])
        let detail = try model(at: 0, credits: credits)
        #expect(detail.renews == "Plan renews Nov 15, 2026")
        #expect(detail.credits.first?.label == "Cloud credits")
        #expect(detail.credits.count == 1)
        #expect(detail.windows.count == 3)
        #expect(detail.windows[1].pace?.tone == .deficit)
    }

    @Test(.comparesWithEnglish) func codexDetailHasResetCredits() throws {
        let expires = try #require(ISO8601DateFormatter().date(from: "2026-10-29T18:33:02Z"))
        let credits = try ProviderCreditsDecoder.decode(fixtureData())["codex"]
        let detail = try model(at: 1, credits: credits, now: expires.addingTimeInterval(-(23 * 3600 + 54 * 60)))
        let credit = try #require(detail.credits.first { $0.label == "Limit Reset Credits" })
        #expect(credit.value == "2 available")
        #expect(credit.secondary == "next expires in 23h 54m")
    }

    @Test func cursorDetailHasNoCredits() throws {
        let credits = try #require(try ProviderCreditsDecoder.decode(fixtureData())["cursor"])
        let detail = try model(at: 2, credits: credits)
        #expect(detail.credits.isEmpty)
    }
}
