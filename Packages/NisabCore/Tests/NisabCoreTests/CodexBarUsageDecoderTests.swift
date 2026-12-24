import Foundation
import Testing
@testable import NisabCore

@Test func decodesThreeProvidersFromFixture() throws {
    let providers = try CodexBarUsageDecoder.decode(Fixture.data("usage-2026-10-28.json"))
    #expect(providers.map(\.provider) == ["claude", "codex", "cursor"])
}

@Test func claudeHasSessionWeeklyAndFableWindow() throws {
    let claude = try CodexBarUsageDecoder.decode(Fixture.data("usage-2026-10-28.json"))[0]
    #expect(claude.primary?.usedPercent == 36)
    #expect(claude.primary?.windowMinutes == 300)
    #expect(claude.secondary?.usedPercent == 32)
    #expect(claude.extraRateWindows.map(\.title) == ["Fable only"])
    #expect(claude.secondaryPace?.deltaPercent == 13)
    #expect(claude.secondaryPace?.etaSeconds == 249_731)
    #expect(claude.primaryPace?.etaSeconds == nil)
    #expect(claude.identity?.loginMethod == "Claude Max 5x")
    #expect(claude.subscriptionRenewsAt == ISO8601DateFormatter().date(from: "2026-11-15T00:00:00Z"))
    #expect(claude.details.first?.rows.first?.value == "$250.00 of $250.00 remaining")
}

@Test func codexHasResetCredits() throws {
    let codex = try CodexBarUsageDecoder.decode(Fixture.data("usage-2026-10-28.json"))[1]
    #expect(codex.resetCredits?.available == 2)
    #expect(codex.identity?.loginMethod == "plus")
}

@Test func cursorHasFractionalTotalWindowOnly() throws {
    let cursor = try CodexBarUsageDecoder.decode(Fixture.data("usage-2026-10-28.json"))[2]
    #expect(cursor.primary?.usedPercent == 3.8)
    #expect(cursor.primaryLabel == "Total")
    #expect(cursor.secondary == nil)
    #expect(cursor.secondaryPace == nil)
}

@Test func evenPaceStageIsRead() throws {
    let claude = try CodexBarUsageDecoder.decode(Fixture.data("usage-2026-12-24-v0.88.json"))[0]
    #expect(claude.primaryPace?.stage == .onTrack)
}

@Test func unknownPaceStageDecodesAsUnknown() throws {
    let json = #"""
    [{"provider":"claude",
      "usage":{"primary":{"usedPercent":1,"resetsAt":"2026-10-28T19:10:00Z","windowMinutes":300}},
      "pace":{"primary":{"deltaPercent":0,"expectedUsedPercent":0,"willLastToReset":true,"stage":"somethingNew","summary":""}}}]
    """#
    let p = try CodexBarUsageDecoder.decode(Data(json.utf8))[0]
    #expect(p.primaryPace?.stage == .unknown)
}

@Test func providerWithErrorAndNoUsageKeepsOthers() throws {
    let json = #"[{"provider":"claude","error":"Cookie expired"},{"provider":"codex","usage":{"primary":{"usedPercent":5,"resetsAt":"2026-10-28T22:58:41Z","windowMinutes":300}}}]"#
    let providers = try CodexBarUsageDecoder.decode(Data(json.utf8))
    #expect(providers[0].error == "Cookie expired")
    #expect(providers[0].primary == nil)
    #expect(providers[1].primary?.usedPercent == 5)
}

@Test func nonArrayTopLevelThrows() {
    #expect(throws: (any Error).self) { try CodexBarUsageDecoder.decode(Data("{}".utf8)) }
}

@Test func elementWithoutUsageOrErrorGetsDefaultError() throws {
    let providers = try CodexBarUsageDecoder.decode(Data(#"[{"provider":"cursor"}]"#.utf8))
    #expect(providers[0].error == "No usage data")
    #expect(providers[0].primaryLabel == "Session")
    #expect(providers[0].secondaryLabel == "Weekly")
}

@Test(arguments: ["usage-2026-10-28.json", "usage-2026-11-10-v0.84.json", "usage-provider-failure-synthetic.json"])
func encodedProviderUsageDecodesBackEqual(fixture: String) throws {
    let original = try CodexBarUsageDecoder.decode(Fixture.data(fixture))
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    let again = try CodexBarUsageDecoder.decode(encoder.encode(original))
    #expect(again == original)
}

@Test func decodesVersion084Fixture() throws {
    let providers = try CodexBarUsageDecoder.decode(Fixture.data("usage-2026-11-10-v0.84.json"))
    #expect(providers.map(\.provider) == ["claude", "codex", "cursor"])
    #expect(providers.allSatisfy { $0.error == nil })
    #expect(providers[0].details.first?.title == nil)
    #expect(providers[0].details.first?.rows.first?.label == "Limit Reset Credits")
    #expect(providers[0].details.first?.rows.first?.value == "3 available")
}

@Test func detailsNullDecodesAsEmpty() throws {
    let json = #"[{"provider":"claude","usage":{"details":null,"primary":{"usedPercent":1,"resetsAt":"2026-10-28T19:10:00Z","windowMinutes":300}}}]"#
    let p = try CodexBarUsageDecoder.decode(Data(json.utf8))[0]
    #expect(p.error == nil)
    #expect(p.details.isEmpty)
    #expect(p.primary?.usedPercent == 1)
}

@Test func malformedDetailRowIsDroppedNotFatal() throws {
    let json = #"[{"provider":"claude","usage":{"details":[{"rows":[{"label":"A","value":"1"},{"label":"B"}]},{"title":5}]}}]"#
    let p = try CodexBarUsageDecoder.decode(Data(json.utf8))[0]
    #expect(p.error == nil)
    #expect(p.details.count == 1)
    #expect(p.details[0].rows.map(\.label) == ["A"])
}

@Test func brokenProviderBecomesErrorCardAndOthersSurvive() throws {
    let json = #"""
    [{"provider":"claude","usage":{"primary":{"usedPercent":"oops"}}},
     {"provider":"codex","usage":{"primary":{"usedPercent":5,"resetsAt":"2026-10-28T22:58:41Z","windowMinutes":300}}}]
    """#
    let providers = try CodexBarUsageDecoder.decode(Data(json.utf8))
    #expect(providers.map(\.provider) == ["claude", "codex"])
    #expect(providers[0].error == "Unreadable data from CodexBar")
    #expect(providers[0].primary == nil)
    #expect(providers[1].primary?.usedPercent == 5)
}

@Test func elementWithoutProviderIsSkipped() throws {
    let json = #"[{"usage":{}},{"provider":"cursor"}]"#
    let providers = try CodexBarUsageDecoder.decode(Data(json.utf8))
    #expect(providers.map(\.provider) == ["cursor"])
}

@Test func usageNullIsTreatedAsMissing() throws {
    let json = #"[{"provider":"claude","usage":null},{"provider":"codex","usage":null,"error":"Cookie expired"},{"provider":"cursor","usage":{},"error":5}]"#
    let providers = try CodexBarUsageDecoder.decode(Data(json.utf8))
    #expect(providers[0].error == "No usage data")
    #expect(providers[1].error == "Cookie expired")
    #expect(providers[2].error == nil)
}

@Test func objectErrorWithoutUsageUsesItsMessage() throws {
    let json = #"[{"provider":"claude","error":{"code":1,"message":"Cookie expired","kind":"provider"}},{"provider":"codex","error":{"code":1}}]"#
    let providers = try CodexBarUsageDecoder.decode(Data(json.utf8))
    #expect(providers[0].error == "Cookie expired")
    #expect(providers[0].primary == nil)
    #expect(providers[1].error == "No usage data")
}

@Test func numericErrorWithoutUsageIsNoUsageData() throws {
    let providers = try CodexBarUsageDecoder.decode(Data(#"[{"provider":"claude","error":1}]"#.utf8))
    #expect(providers[0].error == "No usage data")
}

@Test func objectErrorWithUsageIsAnErrorCard() throws {
    let json = #"[{"provider":"claude","error":{"code":1,"message":"Cookie expired"},"usage":{"primary":{"usedPercent":1}}}]"#
    let p = try CodexBarUsageDecoder.decode(Data(json.utf8))[0]
    #expect(p.error == "Cookie expired")
    #expect(p.primary == nil)
}

@Test func syntheticProviderFailureFixture() throws {
    let providers = try CodexBarUsageDecoder.decode(Fixture.data("usage-provider-failure-synthetic.json"))
    #expect(providers.map(\.provider) == ["claude", "codex", "cursor"])
    #expect(providers[0].error == nil)
    #expect(providers[0].primary?.usedPercent == 30)
    #expect(providers[0].secondaryPace?.etaSeconds == 302_400)
    #expect(providers[1].error == "Codex session expired. Run codex login to sign in again.")
    #expect(providers[1].primary == nil)
    #expect(providers[1].secondary == nil)
    #expect(providers[2].error == nil)
    #expect(providers[2].primary?.usedPercent == 12.5)
    #expect(providers[2].primaryLabel == "Total")
}

@Test func windowWithoutResetOrLengthDecodes() throws {
    let json = #"[{"provider":"cursor","usage":{"primary":{"usedPercent":40},"secondary":{"usedPercent":10,"resetsAt":"2026-10-28T19:10:00Z"}}}]"#
    let p = try CodexBarUsageDecoder.decode(Data(json.utf8))[0]
    #expect(p.error == nil)
    #expect(p.primary == RateWindow(usedPercent: 40))
    #expect(p.secondary?.resetsAt == ISO8601DateFormatter().date(from: "2026-10-28T19:10:00Z"))
    #expect(p.secondary?.windowMinutes == nil)
}

@Test func fractionalPaceNumbersRound() throws {
    let json = #"""
    [{"provider":"claude",
      "usage":{"primary":{"usedPercent":1}},
      "pace":{"primary":{"deltaPercent":12.6,"expectedUsedPercent":44.4,"etaSeconds":3599.5,"willLastToReset":false,"stage":"ahead","summary":""},
              "secondary":{"deltaPercent":-2.5,"expectedUsedPercent":7,"etaSeconds":null,"willLastToReset":true,"stage":"onTrack","summary":""}}}]
    """#
    let p = try CodexBarUsageDecoder.decode(Data(json.utf8))[0]
    #expect(p.error == nil)
    #expect(p.primaryPace?.deltaPercent == 13)
    #expect(p.primaryPace?.expectedUsedPercent == 44)
    #expect(p.primaryPace?.etaSeconds == 3600)
    #expect(p.secondaryPace?.deltaPercent == -3)
    #expect(p.secondaryPace?.expectedUsedPercent == 7)
    #expect(p.secondaryPace?.etaSeconds == nil)
}

@Test func outOfRangePaceNumberMakesAnErrorCard() throws {
    let json = #"""
    [{"provider":"claude","usage":{"primary":{"usedPercent":1}},
      "pace":{"primary":{"deltaPercent":1e300,"expectedUsedPercent":1,"willLastToReset":true,"stage":"onTrack","summary":""}}}]
    """#
    let p = try CodexBarUsageDecoder.decode(Data(json.utf8))[0]
    #expect(p.error == "Unreadable data from CodexBar")
}

@Test func decodeFailureSummaryNamesCaseAndPathWithoutValues() throws {
    let json = Data(#"[{"provider":"claude","usage":{"primary":{"usedPercent":"secret@example.com"}}}]"#.utf8)
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    let error = try #require(throws: DecodingError.self) { try decoder.decode([ProviderUsage].self, from: json) }
    let summary = CodexBarUsageDecoder.failureSummary(error)
    #expect(summary.kind == "typeMismatch")
    #expect(summary.path == "[0].usage.primary.usedPercent")
}

@Test func reportedErrorWithMalformedMetadataKeepsMessage() throws {
    let providers = try CodexBarUsageDecoder.decode(Data(#"[{"provider":"claude","source":2,"error":"Not logged in"}]"#.utf8))
    #expect(providers.map(\.provider) == ["claude"])
    #expect(providers[0].error == "Not logged in")
}

@Test func objectReportedErrorWithMalformedMetadataKeepsMessage() throws {
    let providers = try CodexBarUsageDecoder.decode(Data(#"[{"provider":"claude","source":2,"error":{"message":"Not logged in"}}]"#.utf8))
    #expect(providers.map(\.provider) == ["claude"])
    #expect(providers[0].error == "Not logged in")
}

@Test func malformedMetadataWithoutErrorStaysUnreadable() throws {
    let providers = try CodexBarUsageDecoder.decode(Data(#"[{"provider":"x","source":2}]"#.utf8))
    #expect(providers.map(\.provider) == ["x"])
    #expect(providers[0].error == ProviderUsage.unreadableMessage)
}
