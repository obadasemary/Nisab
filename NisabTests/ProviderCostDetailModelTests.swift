import Foundation
import NisabCore
import Testing
@testable import Nisab

private final class CostDetailBundleToken {}

@Suite struct ProviderCostDetailModelTests {
    private let now = Date(timeIntervalSince1970: 1_794_859_200)
    private let capture = Date(timeIntervalSince1970: 1_794_852_000)

    private func history(_ provider: String) throws -> CostHistory {
        let bundle = Bundle(for: CostDetailBundleToken.self)
        let url = try #require(bundle.url(forResource: "cost-synthetic-365", withExtension: "json"))
        let costs = try CodexBarCostDecoder.decode(Data(contentsOf: url))
        let cost = try #require(costs.first { $0.provider == provider })
        return CostHistory(cost: cost, capturedAt: capture, timeZone: try #require(TimeZone(identifier: "UTC")))
    }

    private func usage(_ provider: String, secondary: Bool) throws -> ProviderUsage {
        let window = secondary
            ? #","secondary":{"usedPercent":40,"resetsAt":"2026-11-19T12:00:00Z","windowMinutes":10080}"#
            : ""
        let json = #"[{"provider":"\#(provider)","usage":{"updatedAt":"2026-11-16T18:00:00Z","primary":{"usedPercent":10}\#(window)}}]"#
        return try #require(CodexBarUsageDecoder.decode(Data(json.utf8)).first)
    }

    private func model(_ provider: String, secondary: Bool = true, at date: Date? = nil, stale: String? = nil) throws -> ProviderCostDetailModel? {
        ProviderCostDetailModel(
            history: try history(provider),
            usage: try usage(provider, secondary: secondary),
            staleMessage: stale,
            now: date ?? now
        )
    }

    @Test(.comparesWithEnglish) func claudeStats() throws {
        let detail = try #require(try model("claude"))
        #expect(detail.stats == [
            .init(label: "Today", value: "$10.00", detail: "1.0M tokens"),
            .init(label: "Current window", value: "$40.00", detail: "est."),
            .init(label: "30d cost", value: "$300.00", detail: nil),
            .init(label: "30d tokens", value: "30.0M", detail: nil)
        ])
        #expect(detail.daily.count == 30)
        #expect(detail.topModel == "claude-opus-5-5 · $240.00")
        #expect(detail.notes.isEmpty)
    }

    @Test(.comparesWithEnglish) func windowsHaveFourLabelledRows() throws {
        let detail = try #require(try model("claude"))
        #expect(detail.windows.map(\.label) == ["Current", "Previous", "2 ago", "3 ago"])
        #expect(detail.windows[0].range == "Nov 12 – Nov 19")
        #expect(detail.windows[1].range == "Nov 5 – Nov 12")
        #expect(detail.windows[0].value == "$40.00")
    }

    @Test(.comparesWithEnglish) func cursorWithoutSecondaryHasNoWindowsOrCurrentWindowStat() throws {
        let detail = try #require(try model("cursor", secondary: false))
        #expect(detail.windows.isEmpty)
        #expect(detail.stats.map(\.label) == ["Today", "30d cost", "30d tokens"])
    }

    @Test func noHistoryMeansNoModel() throws {
        let missing = ProviderCostDetailModel(history: nil, usage: try usage("claude", secondary: true), staleMessage: nil, now: now)
        #expect(missing == nil)
    }

    @Test(.comparesWithEnglish) func todayDashAfterMidnight() throws {
        let tomorrow = Date(timeIntervalSince1970: 1_794_859_200 + 5 * 3600)
        let detail = try #require(try model("claude", at: tomorrow))
        #expect(detail.stats[0] == .init(label: "Today", value: "—", detail: nil))
    }

    @Test(.comparesWithEnglish) func unpricedNoteForCodex() throws {
        let detail = try #require(try model("codex"))
        #expect(detail.notes == ["Some usage is unpriced"])
    }

    @Test func staleMessageIsCarried() throws {
        let detail = try #require(try model("claude", stale: "Cost data from 6:00 PM"))
        #expect(detail.staleMessage == "Cost data from 6:00 PM")
    }
}
