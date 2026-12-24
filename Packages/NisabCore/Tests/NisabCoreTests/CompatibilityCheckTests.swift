import Foundation
import Testing
@testable import NisabCore

@Suite struct CompatibilityCheckTests {
    private static func window(_ used: Double = 10) -> [String: Any] {
        ["usedPercent": used, "resetsAt": "2026-11-10T13:10:00Z", "windowMinutes": 300]
    }

    private static func pace() -> [String: Any] {
        ["deltaPercent": 1, "expectedUsedPercent": 5, "willLastToReset": true, "stage": "onTrack", "summary": "On pace"]
    }

    private static func row(_ label: String, value: String? = "1") -> [String: Any] {
        var row: [String: Any] = ["label": label]
        row["value"] = value
        return row
    }

    private static func element(
        _ name: String,
        primary: Bool = true,
        secondary: Bool = true,
        usage extra: [String: Any] = [:],
        root: [String: Any] = [:]
    ) -> [String: Any] {
        var usage: [String: Any] = [:]
        if primary { usage["primary"] = window() }
        if secondary { usage["secondary"] = window(20) }
        usage.merge(extra) { _, new in new }
        var element: [String: Any] = ["provider": name, "usage": usage]
        element.merge(root) { _, new in new }
        return element
    }

    private static func run(
        _ elements: [Any],
        version: String = "0.84.0",
        build: String = "b1",
        baseline: UsageShape? = nil
    ) throws -> CompatibilityReport {
        let data = try JSONSerialization.data(withJSONObject: elements)
        let providers = try CodexBarUsageDecoder.decode(data)
        return CompatibilityCheck.evaluate(json: data, providers: providers, cliVersion: version, helperBuild: build, baseline: baseline)
    }

    private static func fixture(_ name: String, version: String, build: String = "b1", baseline: UsageShape? = nil) throws -> CompatibilityReport {
        let data = try Fixture.data(name)
        let providers = try CodexBarUsageDecoder.decode(data)
        return CompatibilityCheck.evaluate(json: data, providers: providers, cliVersion: version, helperBuild: build, baseline: baseline)
    }

    private static func shape(_ entries: [ProviderShape], build: String = "b1") -> UsageShape {
        UsageShape(helperBuild: build, providers: entries, keyPaths: [])
    }

    @Test func fixture084IsOkWithoutBaseline() throws {
        let report = try Self.fixture("usage-2026-11-10-v0.84.json", version: "0.84.0")
        #expect(report.verdict == .ok)
        #expect(report.issues.isEmpty)
        #expect(report.baseline?.providers.map(\.provider) == ["claude", "codex", "cursor"])
        #expect(report.newKeyPaths.isEmpty)
    }

    @Test func fixture082ThenFixture084IsOk() throws {
        let first = try Self.fixture("usage-2026-10-28.json", version: "0.82.0")
        #expect(first.verdict == .ok)
        let baseline = try #require(first.baseline)
        let report = try Self.fixture("usage-2026-11-10-v0.84.json", version: "0.84.0", baseline: baseline)
        #expect(report.verdict == .ok)
        #expect(report.issues.isEmpty)
        #expect(report.newKeyPaths.contains("codex.usage.planObservation"))
        let merged = try #require(report.baseline)
        #expect(!merged.providers.isEmpty)
        #expect(merged.providers.allSatisfy { $0.cliVersion == "0.84.0" })
    }

    @Test func keyPathsUseArrayMarkersAndProviderPrefix() throws {
        let report = try Self.fixture("usage-2026-11-10-v0.84.json", version: "0.84.0")
        let paths = try #require(report.baseline?.keyPaths)
        #expect(paths.contains("claude.usage.details[].rows[].secondaryValue"))
        #expect(paths == Array(Set(paths)).sorted())
        #expect(paths.allSatisfy { $0.split(separator: ".").count <= 5 })
    }

    @Test func unreadableProviderIsDegraded() throws {
        let baseline = Self.shape([ProviderShape(provider: "claude", cliVersion: "0.84.0", hasPrimary: true, hasSecondary: true)])
        let broken = Self.element("cursor", usage: ["primary": ["usedPercent": "high"]], root: [:])
        let report = try Self.run([Self.element("claude"), broken], baseline: baseline)
        #expect(report.verdict == .degraded)
        #expect(report.issues == [.unreadableProvider("cursor")])
        #expect(report.issueLines == ["Cursor: unreadable"])
        #expect(report.baseline == baseline)
    }

    @Test func droppedDetailRowsAreCounted() throws {
        let section: [String: Any] = ["rows": [Self.row("a"), Self.row("b", value: nil), Self.row("c", value: nil)]]
        let report = try Self.run([Self.element("claude", usage: ["details": [section]])])
        #expect(report.verdict == .degraded)
        #expect(report.issues == [.droppedItems(provider: "claude", item: .detailRow, count: 2)])
        #expect(report.issueLines == ["Claude: 2 detail rows skipped"])
    }

    @Test func droppedExtraWindowIsCounted() throws {
        let good: [String: Any] = ["id": "a", "title": "A", "window": Self.window()]
        let bad: [String: Any] = ["id": "b", "window": Self.window()]
        let report = try Self.run([Self.element("claude", usage: ["extraRateWindows": [good, bad]])])
        #expect(report.issues == [.droppedItems(provider: "claude", item: .extraWindow, count: 1)])
        #expect(report.issueLines == ["Claude: 1 extra window skipped"])
    }

    @Test func droppedDetailSectionIsCounted() throws {
        let good: [String: Any] = ["rows": [Self.row("a")]]
        let bad: [String: Any] = ["rows": "nope"]
        let report = try Self.run([Self.element("claude", usage: ["details": [good, bad]])])
        #expect(report.issues == [.droppedItems(provider: "claude", item: .detailSection, count: 1)])
        #expect(report.issueLines == ["Claude: 1 detail section skipped"])
    }

    @Test func nullCollectionsCountAsZero() throws {
        let report = try Self.run([Self.element("claude", usage: ["details": NSNull()])])
        #expect(report.verdict == .ok)
        #expect(report.issues.isEmpty)
    }

    @Test func elementWithoutProviderIsDropped() throws {
        let report = try Self.run([["usage": ["primary": Self.window()]], Self.element("cursor")])
        #expect(report.issues == [.droppedItems(provider: "?", item: .providerEntry, count: 1)])
        #expect(report.issueLines == ["CodexBar: 1 provider entry skipped"])
    }

    @Test func nonObjectElementIsDropped() throws {
        let report = try Self.run([NSNull(), Self.element("cursor")])
        #expect(report.issues == [.droppedItems(provider: "?", item: .providerEntry, count: 1)])
        #expect(report.issueLines == ["CodexBar: 1 provider entry skipped"])
    }

    @Test func weeklyLimitLostSinceUpdate() throws {
        let baseline = Self.shape([ProviderShape(provider: "codex", cliVersion: "0.84.0", hasPrimary: true, hasSecondary: true)])
        let report = try Self.run([Self.element("codex", secondary: false)], version: "0.85.0", baseline: baseline)
        #expect(report.verdict == .degraded)
        #expect(report.issues == [.lostSinceUpdate(provider: "codex", item: .weeklyLimit, version: "0.85.0")])
        #expect(report.issueLines == ["Codex: weekly limit missing in 0.85.0"])
        #expect(report.baseline == baseline)
    }

    @Test func sessionLimitLostSinceUpdate() throws {
        let baseline = Self.shape([ProviderShape(provider: "codex", cliVersion: "0.84.0", hasPrimary: true, hasSecondary: false)])
        let report = try Self.run([Self.element("codex", primary: false, secondary: false)], version: "0.85.0", baseline: baseline)
        #expect(report.issueLines == ["Codex: session limit missing in 0.85.0"])
    }

    @Test func missingProviderLostSinceUpdate() throws {
        let baseline = Self.shape([
            ProviderShape(provider: "claude", cliVersion: "0.84.0", hasPrimary: true, hasSecondary: true),
            ProviderShape(provider: "cursor", cliVersion: "0.84.0", hasPrimary: true, hasSecondary: false),
        ])
        let report = try Self.run([Self.element("claude")], version: "0.85.0", baseline: baseline)
        #expect(report.issues == [.lostSinceUpdate(provider: "cursor", item: .provider, version: "0.85.0")])
        #expect(report.issueLines == ["Cursor: missing in 0.85.0"])
    }

    @Test func paceAndDetailsChangesAreNotIssues() throws {
        let section: [String: Any] = ["rows": [Self.row("a")]]
        let extra: [String: Any] = ["id": "a", "title": "A", "window": Self.window()]
        let before = Self.element(
            "claude",
            usage: ["details": [section], "extraRateWindows": [extra]],
            root: ["pace": ["primary": Self.pace(), "secondary": Self.pace()]]
        )
        let first = try Self.run([before], version: "0.84.0")
        let baseline = try #require(first.baseline)
        let report = try Self.run([Self.element("claude")], version: "0.85.0", baseline: baseline)
        #expect(report.verdict == .ok)
        #expect(report.issues.isEmpty)
    }

    @Test func sameVersionSkipsRule3() throws {
        let baseline = Self.shape([ProviderShape(provider: "codex", cliVersion: "0.84.0", hasPrimary: true, hasSecondary: true)])
        let report = try Self.run([Self.element("codex", secondary: false)], version: "0.84.0", baseline: baseline)
        #expect(report.verdict == .ok)
    }

    @Test func differentHelperBuildSkipsRule3() throws {
        let baseline = Self.shape([ProviderShape(provider: "codex", cliVersion: "0.84.0", hasPrimary: true, hasSecondary: true)], build: "b0")
        let report = try Self.run([Self.element("codex", secondary: false)], version: "0.85.0", baseline: baseline)
        #expect(report.verdict == .ok)
        #expect(report.baseline?.helperBuild == "b1")
        #expect(report.baseline?.providers == [ProviderShape(provider: "codex", cliVersion: "0.85.0", hasPrimary: true, hasSecondary: false)])
    }

    @Test func unknownVersionsSkipRule3() throws {
        let unknownEntry = Self.shape([ProviderShape(provider: "codex", cliVersion: "unknown", hasPrimary: true, hasSecondary: true)])
        let fromUnknown = try Self.run([Self.element("codex", secondary: false)], version: "0.85.0", baseline: unknownEntry)
        #expect(fromUnknown.verdict == .ok)

        let known = Self.shape([ProviderShape(provider: "codex", cliVersion: "0.84.0", hasPrimary: true, hasSecondary: true)])
        let toUnknown = try Self.run([Self.element("codex", secondary: false)], version: "unknown", baseline: known)
        #expect(toUnknown.verdict == .ok)
    }

    @Test func providerReportedErrorAfterUpdateIsNotAnIssue() throws {
        let baseline = Self.shape([ProviderShape(provider: "claude", cliVersion: "0.84.0", hasPrimary: true, hasSecondary: true)])
        let report = try Self.run([["provider": "claude", "error": "Not logged in"]], version: "0.85.0", baseline: baseline)
        #expect(report.verdict == .ok)
        #expect(report.issues.isEmpty)
    }

    @Test func providerErrorDoesNotEraseBaseline() throws {
        let cycleA = try Self.run([Self.element("claude"), Self.element("codex")], version: "0.84.0")
        let baselineA = try #require(cycleA.baseline)

        let cycleB = try Self.run([["provider": "claude", "error": "Not logged in"], Self.element("codex")], version: "0.85.0", baseline: baselineA)
        #expect(cycleB.verdict == .ok)
        let baselineB = try #require(cycleB.baseline)
        let claude = try #require(baselineB.providers.first { $0.provider == "claude" })
        #expect(claude.cliVersion == "0.84.0")
        #expect(claude.hasSecondary)
        #expect(baselineB.providers.first { $0.provider == "codex" }?.cliVersion == "0.85.0")
        #expect(baselineB.keyPaths.contains("claude.usage.secondary"))

        let cycleC = try Self.run([Self.element("claude", secondary: false), Self.element("codex")], version: "0.85.0", baseline: baselineB)
        #expect(cycleC.issues == [.lostSinceUpdate(provider: "claude", item: .weeklyLimit, version: "0.85.0")])
    }

    @Test func absentProviderLeavesBaselineOnOk() throws {
        let first = try Self.run([Self.element("claude"), Self.element("cursor")], version: "0.84.0")
        let baseline = try #require(first.baseline)
        let report = try Self.run([Self.element("claude")], version: "0.84.0", baseline: baseline)
        #expect(report.verdict == .ok)
        #expect(report.baseline?.providers.map(\.provider) == ["claude"])
        #expect(report.baseline?.keyPaths.contains { $0.hasPrefix("cursor.") } == false)
    }

    @Test func issueLinesCapAtFive() throws {
        let broken: [Any] = (1...7).map { Self.element("p\($0)", usage: ["primary": ["usedPercent": "high"]]) }
        let report = try Self.run(broken)
        #expect(report.issues.count == 7)
        #expect(report.issueLines.count == 5)
    }

    @Test func unreadableReport() {
        let report = CompatibilityCheck.unreadable()
        #expect(report.verdict == .unreadable)
        #expect(report.issues == [.outputUnreadable])
        #expect(report.issueLines == ["CodexBar output could not be read"])
        #expect(report.baseline == nil)
    }

    @Test func newKeyUnderUnchangedVersionIsListed() throws {
        let baseline = try #require(try Self.run([Self.element("claude")]).baseline)
        let report = try Self.run([Self.element("claude", usage: ["newThing": 1])], baseline: baseline)
        #expect(report.newKeyPaths == ["claude.usage.newThing"])
    }

    @Test func newKeysIgnoreBaselineFromAnotherHelperBuild() throws {
        let baseline = try #require(try Self.run([Self.element("claude")]).baseline)
        let report = try Self.run([Self.element("claude", usage: ["newThing": 1])], build: "b2", baseline: baseline)
        #expect(report.newKeyPaths.isEmpty)
    }
}
