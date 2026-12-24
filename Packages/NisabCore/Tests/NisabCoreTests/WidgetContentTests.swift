import Foundation
import Testing
@testable import NisabCore

@Suite struct WidgetContentTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func noSnapshotIsExplicit() {
        let content = WidgetContent(snapshot: nil, now: now)
        #expect(content.hasNoData)
        #expect(content.providers.isEmpty)
        #expect(content.generatedAt == nil)
        #expect(!content.isStale)
    }

    @Test func selectionOrderingAndLimits() throws {
        let snapshot = try snapshot("""
        [{"provider":"failed","error":"secret"},{"provider":"codex","usage":{}},{"provider":"claude","usage":{}}]
        """)
        let automatic = WidgetContent(snapshot: snapshot, maximumProviderCount: 2, now: now)
        #expect(automatic.providers.map(\.identifier) == ["codex", "claude"])
        #expect(!automatic.hasNoData)
        #expect(WidgetContent(snapshot: snapshot, now: now).providers.map(\.identifier) == ["codex", "claude", "failed"])
        let explicit = WidgetContent(snapshot: snapshot, providerIdentifiers: ["claude", "missing", "claude", "codex"], now: now)
        #expect(explicit.providers.map(\.identifier) == ["claude", "missing", "codex"])
        #expect(explicit.providers[1].error == .unavailable)
        #expect(explicit.providers[1].error?.message() == "Unavailable")
        #expect(explicit.providers[1].windows.isEmpty)
        #expect(WidgetContent(snapshot: snapshot, maximumProviderCount: 0, now: now).providers.isEmpty)
        #expect(WidgetContent(snapshot: snapshot, maximumProviderCount: -1, now: now).providers.isEmpty)
    }

    @Test func windowsUseAppWordingAndOrder() throws {
        let snapshot = try snapshot("""
        [{"provider":"claude","rateWindowLabels":{"primary":"Session limit","secondary":"Weekly limit"},"usage":{
        "primary":{"usedPercent":123,"resetsAt":"2027-01-15T09:00:00Z"},"secondary":{"usedPercent":-5},
        "extraRateWindows":[{"id":"extra","title":"Extra","window":{"usedPercent":10}}]}}]
        """)
        let content = WidgetContent(snapshot: snapshot, now: now)
        let provider = try #require(content.providers.first)
        #expect(provider.title == "Claude")
        #expect(provider.windows.map(\.label) == ["Session limit", "Weekly limit"])
        #expect(provider.windows.map(\.usedPercent) == [123, -5])
        #expect(provider.windows.map(\.fraction) == [1, 0])
        #expect(provider.windows[0].resetsAt != nil)
        #expect(provider.windows[1].countdown == nil)
        #expect(content.generatedAt == snapshot.generatedAt)
    }

    @Test func antigravityShowsGeminiSessionAndWeekly() throws {
        let snapshot = try UsageSnapshot(generatedAt: now, cliVersion: "1", macName: "Mac", usageJSON: Fixture.data("usage-2026-12-24-v0.88.json"))
        let content = WidgetContent(snapshot: snapshot, providerIdentifiers: ["antigravity"], now: now)
        let provider = try #require(content.providers.first)
        #expect(provider.windows.map(\.label) == ["Gemini 5-hour", "Gemini weekly"])
        #expect(provider.windows.map(\.usedPercent) == [85.25, 40.5])
    }

    @Test(arguments: [Double.nan, .infinity, -.infinity, -100, 0, 42.5, 100, Double.greatestFiniteMagnitude])
    func percentagesAreSafe(value: Double) {
        let window = WidgetContent.WindowEntry(label: "Session", window: RateWindow(usedPercent: value), now: now)
        #expect(window.usedPercent.isFinite)
        #expect((0...1).contains(window.fraction))
        if value.isFinite { #expect(window.usedPercent == value) }
    }

    @Test(arguments: [-3600.0, 0, 30, 60, 61, 3600])
    func countdownUsesExistingFormatter(offset: Double) {
        let reset = now.addingTimeInterval(offset)
        let window = WidgetContent.WindowEntry(label: "Session", window: RateWindow(usedPercent: 1, resetsAt: reset), now: now)
        #expect(window.countdown == CountdownFormatter.resets(reset, now: now))
        if offset <= 60 { #expect(window.countdown == "resetting…") }
    }

    @Test func freshnessMatchesExistingRule() throws {
        let snapshot = try snapshot("[]")
        for offset in [0.0, 660, 660.0001, 661, 43_200] {
            let date = now.addingTimeInterval(offset)
            #expect(WidgetContent(snapshot: snapshot, now: date).isStale == Freshness.isStale(generatedAt: now, now: date))
        }
    }

    @Test(arguments: [false, true])
    func entriesDoNotCarryPrivateDetails(isDetailed: Bool) throws {
        let snapshot = try snapshot("""
        [{"provider":"claude","usage":{"identity":{"accountEmail":"secret@example.com","loginMethod":"PrivatePlan",
        "accountOrganization":"SecretOrg"},"primary":{"usedPercent":10}}},
        {"provider":"codex","error":"/Users/private/login secret@example.com SecretOrg PrivatePlan"}]
        """)
        let content = WidgetContent(snapshot: snapshot, isDetailed: isDetailed, now: now)
        #expect(content.providers[1].error == .failed)
        #expect(content.providers[1].error?.message() == "Could not load usage")
        #expect(content.providers[1].windows.isEmpty)
        #expect(content.providers[1].pace == nil)
        let representation = String(reflecting: content)
        for secret in ["secret@example.com", "PrivatePlan", "SecretOrg", "/Users/private/login", "Private Mac"] {
            #expect(!representation.contains(secret))
        }
    }

    @Test func detailedShowsEveryLimitAndOnePace() throws {
        let provider = try #require(WidgetContent(snapshot: detailed(), isDetailed: true, now: now).providers.first)
        #expect(provider.windows.map(\.label) == ["Session", "Weekly", "Fable only", "Extra"])
        #expect(provider.pace == PaceText(headline: "7% in deficit", detail: nil, tone: .deficit))
    }

    @Test func otherSizesKeepTwoLimitsAndNoPace() throws {
        let provider = try #require(WidgetContent(snapshot: detailed(), now: now).providers.first)
        #expect(provider.windows.map(\.label) == ["Session", "Weekly"])
        #expect(provider.pace == nil)
    }

    @Test func detailedUsesTheSessionPaceWithoutAWeeklyOne() throws {
        let snapshot = try snapshot("""
        [{"provider":"claude","pace":{"primary":\(pace(-12))},"usage":{
        "primary":{"usedPercent":20,"resetsAt":"2027-01-15T08:05:00Z"},"secondary":{"usedPercent":20,"resetsAt":"2027-01-15T08:01:00Z"}}}]
        """)
        let early = WidgetContent(snapshot: snapshot, isDetailed: true, now: now.addingTimeInterval(120))
        #expect(early.providers[0].pace == PaceText(headline: "12% in reserve", detail: nil, tone: .reserve))
        #expect(WidgetContent(snapshot: snapshot, isDetailed: true, now: now.addingTimeInterval(300)).providers[0].pace == nil)
    }

    @Test func paceEndsAtItsReset() throws {
        let snapshot = try detailed(generatedAt: now.addingTimeInterval(3_500))
        #expect(WidgetContent(snapshot: snapshot, isDetailed: true, now: now.addingTimeInterval(3_599)).providers[0].pace != nil)
        #expect(WidgetContent(snapshot: snapshot, isDetailed: true, now: now.addingTimeInterval(3_600)).providers[0].pace == nil)
    }

    @Test func oldReadingHasNoPace() throws {
        let content = WidgetContent(snapshot: try detailed(), isDetailed: true, now: now.addingTimeInterval(661))
        #expect(content.isStale)
        #expect(content.providers[0].pace == nil)
    }

    private func pace(_ delta: Int) -> String {
        #"{"deltaPercent":\#(delta),"expectedUsedPercent":35,"etaSeconds":7200,"willLastToReset":false,"stage":"ahead","summary":""}"#
    }

    private func detailed(generatedAt: Date? = nil) throws -> UsageSnapshot {
        try snapshot("""
        [{"provider":"claude","pace":{"primary":\(pace(-12)),"secondary":\(pace(7))},"usage":{
        "primary":{"usedPercent":71},"secondary":{"usedPercent":42,"resetsAt":"2027-01-15T09:00:00Z"},
        "extraRateWindows":[{"id":"fable","title":"Fable only","window":{"usedPercent":20}},
        {"id":"extra","title":"Extra","window":{"usedPercent":10}}]}}]
        """, generatedAt: generatedAt)
    }

    private func snapshot(_ json: String, generatedAt: Date? = nil) throws -> UsageSnapshot {
        try UsageSnapshot(generatedAt: generatedAt ?? now, cliVersion: "1", macName: "Private Mac", usageJSON: Data(json.utf8))
    }
}
