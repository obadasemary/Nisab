import Foundation
import Testing
@testable import NisabCore

@Suite struct CodexBarCostDecoderTests {
    private func decode(_ json: String) throws -> [ProviderCost] {
        try CodexBarCostDecoder.decode(Data(json.utf8))
    }

    @Test func decodesSyntheticFixture() throws {
        let costs = try CodexBarCostDecoder.decode(Fixture.data("cost-synthetic-365.json"))
        #expect(costs.map(\.provider) == ["claude", "codex", "cursor", "pi"])
        let claude = costs[0]
        #expect(claude.daily.count == 45)
        #expect(claude.daily.first?.date == "2026-10-03")
        #expect(claude.totals?.totalCost == 450)
        #expect(claude.sessionCostUSD == 10)
        #expect(claude.updatedAt == Date(timeIntervalSince1970: 1_794_852_000))
        #expect(costs[2].meteredCostUSD == 4.5)
        #expect(costs[3].error == "Pi history unavailable")
        #expect(costs[3].daily.isEmpty)
    }

    @Test func nullCostsDecode() throws {
        let costs = try CodexBarCostDecoder.decode(Fixture.data("cost-synthetic-365.json"))
        let codex = try #require(costs.first { $0.provider == "codex" })
        let nullDay = try #require(codex.daily.first { $0.date == "2026-11-12" })
        #expect(nullDay.totalCost == nil)
        #expect(nullDay.totalTokens == 100_000)
        #expect(nullDay.modelBreakdowns.first?.cost == nil)
        let lastDay = try #require(codex.daily.first { $0.date == "2026-11-16" })
        #expect(lastDay.modelBreakdowns.contains(ModelCost(modelName: "codex-auto-review", cost: 0, totalTokens: 50_000)))
    }

    @Test func errorAsPlainStringDecodes() throws {
        let costs = try decode(#"[{"provider":"cursor","error":"Cookie source is off","daily":[]}]"#)
        #expect(costs.first?.error == "Cookie source is off")
    }

    @Test func errorObjectWithoutMessageStillReportsError() throws {
        let costs = try decode(#"[{"provider":"cursor","error":{"code":3},"daily":[]}]"#)
        #expect(costs.first?.error == ProviderCost.unspecifiedErrorMessage)
    }

    @Test func errorAsNumberStillReportsError() throws {
        let costs = try decode(#"[{"provider":"cursor","error":7,"daily":[]}]"#)
        #expect(costs.first?.error == ProviderCost.unspecifiedErrorMessage)
    }

    @Test func nullErrorIsNoError() throws {
        let costs = try decode(#"[{"provider":"cursor","error":null,"daily":[]}]"#)
        #expect(costs.first?.error == nil)
    }

    @Test func missingBreakdownsDecodeAsEmpty() throws {
        let costs = try decode("""
        [{"provider":"claude","daily":[
          {"date":"2026-11-01","totalCost":2.5,"totalTokens":10},
          {"date":"2026-11-02","totalCost":3.5,"totalTokens":20,"modelBreakdowns":null}
        ]}]
        """)
        let days = try #require(costs.first?.daily)
        #expect(days.map(\.modelBreakdowns) == [[], []])
        #expect(days.map(\.totalCost) == [2.5, 3.5])
        #expect(days.map(\.totalTokens) == [10, 20])
    }

    @Test func incompleteCountsDecode() throws {
        let costs = try decode("""
        [{"provider":"claude","historyCoverageIsEstablished":false,"daily":[
          {"date":"2026-11-01","incompleteRequestCount":3,
           "modelBreakdowns":[{"modelName":"m","incompleteRequestCount":2}]}
        ]}]
        """)
        let cost = try #require(costs.first)
        #expect(cost.historyCoverageIsEstablished == false)
        #expect(cost.daily.first?.incompleteRequestCount == 3)
        #expect(cost.daily.first?.modelBreakdowns.first?.incompleteRequestCount == 2)
    }

    @Test func malformedElementBecomesErrorAndKeepsOthers() throws {
        let costs = try decode("""
        [{"provider":"codex","daily":"oops"},{"provider":"claude","daily":[]}]
        """)
        #expect(costs.count == 2)
        #expect(costs[0].provider == "codex")
        #expect(costs[0].error == ProviderCost.unreadableMessage)
        #expect(costs[1].provider == "claude")
        #expect(costs[1].error == nil)
    }

    @Test func nonArrayTopLevelThrows() {
        #expect(throws: (any Error).self) { try decode(#"{"provider":"claude"}"#) }
    }

    @Test func encodingDropsProjects() throws {
        let costs = try CodexBarCostDecoder.decode(Fixture.data("cost-synthetic-365.json"))
        let claude = try #require(costs.first)
        let data = try JSONEncoder().encode(claude)
        let text = try #require(String(bytes: data, encoding: .utf8))
        #expect(!text.contains("projects"))
        #expect(!text.contains("path"))
        #expect(!text.contains("/Users/"))
        #expect(try JSONDecoder().decode(ProviderCost.self, from: data) == claude)
    }

    @Test func errorEncodesAsPlainString() throws {
        let costs = try decode(#"[{"provider":"pi","error":{"message":"Pi history unavailable"},"daily":[]}]"#)
        let data = try JSONEncoder().encode(try #require(costs.first))
        let object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(object["error"] as? String == "Pi history unavailable")
        #expect(try JSONDecoder().decode(ProviderCost.self, from: data).error == "Pi history unavailable")
    }

    @Test func decodesPhaseOneCapture() throws {
        let costs = try CodexBarCostDecoder.decode(Fixture.data("cost-2026-10-28.json"))
        #expect(costs.map(\.daily.count) == [25, 9, 4])
    }
}
