import Foundation
import Testing
@testable import NisabCore

private let fixtureTime = Date(timeIntervalSince1970: 1_793_214_000)
private let resetTime = fixtureTime

private func iso(_ date: Date) -> String {
    ISO8601DateFormatter().string(from: date)
}

private func makeSnapshot(_ json: String, at: Date) throws -> UsageSnapshot {
    try UsageSnapshot(generatedAt: at, cliVersion: "0.84.0", macName: "mbp", usageJSON: Data(json.utf8))
}

private func makeSnapshot(elements: [String], at: Date) throws -> UsageSnapshot {
    try makeSnapshot("[" + elements.joined(separator: ",") + "]", at: at)
}

private func fixture(_ name: String, at: Date) throws -> UsageSnapshot {
    try UsageSnapshot(generatedAt: at, cliVersion: "0.84.0", macName: "mbp", usageJSON: Fixture.data(name))
}

private func sessionElement(_ provider: String = "claude", used: Double, resetsAt: Date, windowMinutes: Int = 300) -> String {
    """
    {"provider": "\(provider)", "usage": {"primary": {"usedPercent": \(used), "resetsAt": "\(iso(resetsAt))", "windowMinutes": \(windowMinutes)}}}
    """
}

private func observation(used: Double, resetsAt: Date) -> SessionObservation {
    SessionObservation(usedPercent: used, resetsAt: resetsAt, windowMinutes: 300, observedAt: resetsAt.addingTimeInterval(-600))
}

private func candidates(
    _ snapshot: UsageSnapshot,
    previous: [String: SessionObservation] = [:],
    settings: AlertSettings = .defaults
) -> [AlertCandidate] {
    AlertRules.evaluate(snapshot, previous: previous, settings: settings)
}

struct AlertRulesTests {
    @Test func fixtureTimeIsTheBriefsClock() throws {
        #expect(iso(fixtureTime) == "2026-10-28T19:00:00Z")
    }

    @Test func fixtureDefaults() throws {
        let snapshot = try fixture("usage-2026-10-28.json", at: fixtureTime)
        let found = candidates(snapshot)
        #expect(found.map(\.event.key) == [
            "claude.weekly.weekly.deficit.2026110310",
            "claude.weekly.weekly.runsOut.2026110310",
            "codex.weekly.weekly.runsOut.2026110408",
        ])
        #expect(found.allSatisfy { $0.notifies })
        #expect(found.allSatisfy { $0.event.key == $0.lookupKeys.first && $0.lookupKeys.count == 3 })
        #expect(found.allSatisfy { $0.event.firedAt == fixtureTime })

        let claudeWeekly = try #require(snapshot.providers.first { $0.provider == "claude" }?.secondary?.resetsAt)
        let deficit = found[0].event
        #expect(deficit.provider == "claude")
        #expect(deficit.kind == .weeklyDeficit)
        #expect(deficit.title == "Claude weekly")
        #expect(deficit.body == "13% ahead of pace — runs out in 2d 21h")
        #expect(deficit.threshold == 5)
        #expect(deficit.windowResetsAt == claudeWeekly)

        let claudeRunsOut = found[1].event
        #expect(claudeRunsOut.kind == .weeklyRunsOut)
        #expect(claudeRunsOut.title == "Claude weekly")
        #expect(claudeRunsOut.body == "Runs out 2d 17h before the reset")
        #expect(claudeRunsOut.threshold == 24)

        let codexRunsOut = found[2].event
        #expect(codexRunsOut.provider == "codex")
        #expect(codexRunsOut.title == "Codex weekly")
        #expect(codexRunsOut.body == "Runs out 2d 19h before the reset")
    }

    @Test func runsOutRespectsLead() throws {
        var settings = AlertSettings.defaults
        settings.runsOutLeadHours = 66
        let found = candidates(try fixture("usage-2026-10-28.json", at: fixtureTime), settings: settings)
        #expect(found.filter { $0.event.kind == .weeklyRunsOut }.map(\.event.key) == ["codex.weekly.weekly.runsOut.2026110408"])
    }

    @Test func codexDeficitNeedsFourPoints() throws {
        var settings = AlertSettings.defaults
        settings.weeklyDeficitPoints = 4
        let found = candidates(try fixture("usage-2026-10-28.json", at: fixtureTime), settings: settings)
        let codex = try #require(found.first { $0.event.provider == "codex" && $0.event.kind == .weeklyDeficit })
        #expect(codex.event.body == "4% ahead of pace — runs out in 3d 16h")
        #expect(codex.event.threshold == 4)
        #expect(codex.event.key == "codex.weekly.weekly.deficit.2026110408")
    }

    @Test func cursorTotalUsesWeeklyRulesOnPrimary() throws {
        let element = """
        {"provider": "cursor", "rateWindowLabels": {"primary": "Total"},
         "pace": {"primary": {"deltaPercent": 12, "expectedUsedPercent": 88, "willLastToReset": false, "stage": "ahead", "summary": ""}},
         "usage": {"primary": {"usedPercent": 100, "resetsAt": "2026-11-01T00:00:00Z", "windowMinutes": 44640}}}
        """
        let snapshot = try makeSnapshot(elements: [element], at: fixtureTime)
        let previous = ["cursor": observation(used: 100, resetsAt: fixtureTime.addingTimeInterval(-60))]
        let found = candidates(snapshot, previous: previous)
        #expect(found.count == 1)
        let deficit = try #require(found.first)
        #expect(deficit.event.kind == .weeklyDeficit)
        #expect(deficit.event.key == "cursor.primary.weekly.deficit.2026110100")
        #expect(deficit.event.title == "Cursor total")
        #expect(deficit.event.body == "12% ahead of pace")
        #expect(!found.contains { [.sessionThreshold, .sessionReset].contains($0.event.kind) })
        #expect(AlertRules.observations(in: snapshot).isEmpty)
    }

    @Test func missingPaceSkipsWeeklyRules() throws {
        let snapshot = try fixture("usage-2026-11-10-v0.84.json", at: try #require(ISO8601DateFormatter().date(from: "2026-11-10T10:25:00Z")))
        #expect(snapshot.providers.first { $0.provider == "claude" }?.secondaryPace == nil)
        let found = candidates(snapshot)
        #expect(!found.contains { $0.event.key.hasPrefix("claude.weekly.") })
        #expect(found.isEmpty)
    }

    @Test func extraWindowUsesLocalPace() throws {
        let extraResetsAt = fixtureTime.addingTimeInterval(302_400)
        let element = """
        {"provider": "claude", "usage": {
          "primary": {"usedPercent": 10, "resetsAt": "\(iso(fixtureTime.addingTimeInterval(3600)))", "windowMinutes": 300},
          "extraRateWindows": [{"id": "claude-weekly-scoped-fable", "title": "Fable only",
            "window": {"usedPercent": 70, "resetsAt": "\(iso(extraResetsAt))", "windowMinutes": 10080}}]}}
        """
        let found = candidates(try makeSnapshot(elements: [element], at: fixtureTime))
        #expect(found.count == 2)
        let deficit = try #require(found.first { $0.event.kind == .weeklyDeficit })
        #expect(deficit.event.key == AlertKey.make(
            provider: "claude",
            window: "claude-weekly-scoped-fable",
            rule: .weeklyDeficit,
            threshold: nil,
            resetsAt: extraResetsAt
        ))
        #expect(deficit.event.title == "Claude Fable only")
        #expect(deficit.event.body == "20% ahead of pace — runs out in 1d 12h")
        #expect(deficit.event.windowResetsAt == extraResetsAt)
        let runsOut = try #require(found.first { $0.event.kind == .weeklyRunsOut })
        #expect(runsOut.event.key.hasPrefix("claude.claude-weekly-scoped-fable.weekly.runsOut."))
        #expect(runsOut.event.title == "Claude Fable only")
        #expect(runsOut.event.body == "Runs out 2d before the reset")
    }

    @Test func localPaceEstimatesHalfElapsedWindow() throws {
        let window = RateWindow(usedPercent: 70, resetsAt: fixtureTime.addingTimeInterval(302_400), windowMinutes: 10080)
        let pace = try #require(LocalPace.estimate(window, now: fixtureTime))
        #expect(pace.expectedUsedPercent == 50)
        #expect(pace.deltaPercent == 20)
        #expect(pace.etaSeconds == 129_600)
        #expect(!pace.willLastToReset)
        #expect(pace.stage == .unknown)
        #expect(pace.summary.isEmpty)
        let idle = try #require(LocalPace.estimate(
            RateWindow(usedPercent: 0, resetsAt: fixtureTime.addingTimeInterval(302_400), windowMinutes: 10080),
            now: fixtureTime
        ))
        #expect(idle.etaSeconds == nil)
        #expect(idle.willLastToReset)
    }

    @Test func localPaceNeedsFivePercentElapsed() {
        let early = RateWindow(usedPercent: 40, resetsAt: fixtureTime.addingTimeInterval(604_800 * 0.98), windowMinutes: 10080)
        #expect(LocalPace.estimate(early, now: fixtureTime) == nil)
        #expect(LocalPace.estimate(RateWindow(usedPercent: 40, resetsAt: nil, windowMinutes: 10080), now: fixtureTime) == nil)
        #expect(LocalPace.estimate(RateWindow(usedPercent: 40, resetsAt: fixtureTime.addingTimeInterval(3600), windowMinutes: nil), now: fixtureTime) == nil)
        #expect(LocalPace.estimate(RateWindow(usedPercent: 40, resetsAt: fixtureTime.addingTimeInterval(3600), windowMinutes: 0), now: fixtureTime) == nil)
    }
}

extension AlertRulesTests {
    @Test func sessionThresholdAt80() throws {
        let resetsAt = fixtureTime.addingTimeInterval(34 * 60)
        let found = candidates(try makeSnapshot(elements: [sessionElement(used: 82, resetsAt: resetsAt)], at: fixtureTime))
        #expect(found.count == 1)
        let candidate = try #require(found.first)
        #expect(candidate.notifies)
        #expect(candidate.event.kind == .sessionThreshold)
        #expect(candidate.event.threshold == 80)
        #expect(candidate.event.title == "Claude session")
        #expect(candidate.event.body == "80% used — resets in 34m")
        #expect(candidate.event.key == "claude.session.session.threshold.80.2026102820")
        #expect(candidate.event.windowResetsAt == resetsAt)
        #expect(candidate.lookupKeys.first == candidate.event.key)
        #expect(candidate.lookupKeys.count == 12)
        for value in [80, 90, 95, 100] {
            let keys = AlertKey.lookupKeys(provider: "claude", window: "session", rule: .sessionThreshold, threshold: value, resetsAt: resetsAt)
            #expect(Set(keys).isSubset(of: candidate.lookupKeys))
        }
        #expect(!candidate.lookupKeys.contains { $0.contains(".threshold.70.") })
    }

    @Test func jumpPastBothThresholdsNotifiesHighestOnly() throws {
        let resetsAt = fixtureTime.addingTimeInterval(3600)
        let found = candidates(try makeSnapshot(elements: [sessionElement(used: 100, resetsAt: resetsAt)], at: fixtureTime))
        #expect(found.count == 2)
        let top = try #require(found.first { $0.event.threshold == 100 })
        let lower = try #require(found.first { $0.event.threshold == 80 })
        #expect(top.notifies)
        #expect(!lower.notifies)
        #expect(top.event.body == "100% used — resets in 1h")
        #expect(top.lookupKeys.count == 3)
    }

    @Test func sessionResetFiresOnFreshWindow() throws {
        let snapshot = try makeSnapshot(
            elements: [sessionElement(used: 2, resetsAt: resetTime.addingTimeInterval(5 * 3600))],
            at: resetTime.addingTimeInterval(180)
        )
        let found = candidates(snapshot, previous: ["claude": observation(used: 85, resetsAt: resetTime)])
        #expect(found.count == 1)
        let reset = try #require(found.first)
        #expect(reset.notifies)
        #expect(reset.event.kind == .sessionReset)
        #expect(reset.event.title == "Claude session")
        #expect(reset.event.body == "Reset — 5 hours available")
        #expect(reset.event.threshold == 80)
        #expect(reset.event.key == AlertKey.make(provider: "claude", window: "session", rule: .sessionReset, threshold: nil, resetsAt: resetTime))
        #expect(reset.event.key == "claude.session.session.reset.2026102819")
        #expect(reset.event.windowResetsAt == resetTime)
        #expect(reset.lookupKeys.count == 3)
    }

    @Test(arguments: [5 * 60.0, 5 * 3600.0])
    func idleCodexNeverFires(shift: TimeInterval) throws {
        let snapshot = try makeSnapshot(
            elements: [sessionElement("codex", used: 0, resetsAt: resetTime.addingTimeInterval(shift))],
            at: resetTime.addingTimeInterval(shift - 5 * 3600)
        )
        #expect(candidates(snapshot, previous: ["codex": observation(used: 0, resetsAt: resetTime)]).isEmpty)
    }

    @Test func jitterIsNotAReset() throws {
        let snapshot = try makeSnapshot(
            elements: [sessionElement(used: 84, resetsAt: resetTime.addingTimeInterval(2))],
            at: resetTime.addingTimeInterval(-3600)
        )
        let found = candidates(snapshot, previous: ["claude": observation(used: 85, resetsAt: resetTime)])
        #expect(!found.contains { $0.event.kind == .sessionReset })
    }

    @Test func staleResetSkipped() throws {
        let snapshot = try makeSnapshot(
            elements: [sessionElement(used: 2, resetsAt: resetTime.addingTimeInterval(10 * 3600))],
            at: resetTime.addingTimeInterval(6 * 3600)
        )
        #expect(candidates(snapshot, previous: ["claude": observation(used: 85, resetsAt: resetTime)]).isEmpty)
    }

    @Test func resetUsesLowestThreshold() throws {
        let snapshot = try makeSnapshot(
            elements: [sessionElement(used: 2, resetsAt: resetTime.addingTimeInterval(5 * 3600))],
            at: resetTime.addingTimeInterval(180)
        )
        var ninety = AlertSettings.defaults
        ninety.sessionThresholds = [90]
        #expect(candidates(snapshot, previous: ["claude": observation(used: 85, resetsAt: resetTime)], settings: ninety).isEmpty)
        let high = candidates(snapshot, previous: ["claude": observation(used: 92, resetsAt: resetTime)], settings: ninety)
        #expect(high.map(\.event.kind) == [.sessionReset])
        #expect(high.first?.event.threshold == 90)

        var none = AlertSettings.defaults
        none.sessionThresholds = []
        let fallback = candidates(snapshot, previous: ["claude": observation(used: 85, resetsAt: resetTime)], settings: none)
        #expect(fallback.map(\.event.kind) == [.sessionReset])
        #expect(fallback.first?.event.threshold == 80)
    }

    @Test func resetBodyFollowsWindowLength() throws {
        let previous = ["claude": observation(used: 85, resetsAt: resetTime)]
        let snapshot = try makeSnapshot(
            elements: [sessionElement(used: 2, resetsAt: resetTime.addingTimeInterval(5 * 3600), windowMinutes: 150)],
            at: resetTime.addingTimeInterval(180)
        )
        #expect(candidates(snapshot, previous: previous).first?.event.body == "Reset — 2h 30m available")
    }

    @Test func disabledProviderAndRuleToggles() throws {
        let fixtureSnapshot = try fixture("usage-2026-10-28.json", at: fixtureTime)
        var noClaude = AlertSettings.defaults
        noClaude.disabledProviders = ["claude"]
        #expect(candidates(fixtureSnapshot, settings: noClaude).map(\.event.key) == ["codex.weekly.weekly.runsOut.2026110408"])

        var noDeficit = AlertSettings.defaults
        noDeficit.weeklyDeficitEnabled = false
        #expect(!candidates(fixtureSnapshot, settings: noDeficit).contains { $0.event.kind == .weeklyDeficit })

        var noRunsOut = AlertSettings.defaults
        noRunsOut.runsOutEnabled = false
        #expect(!candidates(fixtureSnapshot, settings: noRunsOut).contains { $0.event.kind == .weeklyRunsOut })

        let fresh = try makeSnapshot(
            elements: [sessionElement(used: 2, resetsAt: resetTime.addingTimeInterval(5 * 3600))],
            at: resetTime.addingTimeInterval(180)
        )
        var noReset = AlertSettings.defaults
        noReset.sessionResetEnabled = false
        #expect(candidates(fresh, previous: ["claude": observation(used: 85, resetsAt: resetTime)], settings: noReset).isEmpty)

        let full = try makeSnapshot(elements: [sessionElement(used: 100, resetsAt: resetTime)], at: resetTime.addingTimeInterval(-600))
        var noThresholds = AlertSettings.defaults
        noThresholds.sessionThresholds = []
        #expect(candidates(full, settings: noThresholds).isEmpty)
    }

    @Test func erroredProviderSkippedAndNotObserved() throws {
        let at = try #require(ISO8601DateFormatter().date(from: "2026-11-10T10:25:00Z"))
        let snapshot = try fixture("usage-provider-failure-synthetic.json", at: at)
        #expect(snapshot.providers.first { $0.provider == "codex" }?.error != nil)
        let previous = ["codex": observation(used: 95, resetsAt: at.addingTimeInterval(-60))]
        #expect(candidates(snapshot, previous: previous).isEmpty)
        let observations = AlertRules.observations(in: snapshot)
        #expect(Set(observations.keys) == ["claude"])
        let claude = try #require(observations["claude"])
        #expect(claude.usedPercent == 30)
        #expect(claude.windowMinutes == 300)
        #expect(claude.observedAt == at)
        #expect(iso(claude.resetsAt) == "2026-11-10T13:10:00Z")
    }

    @Test func fixtureObservationsCoverSessionProvidersOnly() throws {
        let observations = AlertRules.observations(in: try fixture("usage-2026-10-28.json", at: fixtureTime))
        #expect(Set(observations.keys) == ["claude", "codex"])
        #expect(observations["codex"]?.usedPercent == 5)
    }

    @Test func resetNeedsLowerUsage() throws {
        let snapshot = try makeSnapshot(
            elements: [sessionElement(used: 90, resetsAt: resetTime.addingTimeInterval(5 * 3600))],
            at: resetTime.addingTimeInterval(180)
        )
        let found = candidates(snapshot, previous: ["claude": observation(used: 85, resetsAt: resetTime)])
        #expect(!found.contains { $0.event.kind == .sessionReset })
    }

    @Test func resetFiresAtRulingEightBoundaries() throws {
        let previous = ["claude": observation(used: 85, resetsAt: resetTime)]
        func kinds(shift: TimeInterval, at offset: TimeInterval) throws -> [AlertRule] {
            let snapshot = try makeSnapshot(
                elements: [sessionElement(used: 2, resetsAt: resetTime.addingTimeInterval(shift))],
                at: resetTime.addingTimeInterval(offset)
            )
            return candidates(snapshot, previous: previous).map(\.event.kind)
        }
        #expect(try kinds(shift: 3600, at: 180) == [.sessionReset])
        #expect(try kinds(shift: 3599, at: 180).isEmpty)
        #expect(try kinds(shift: 10 * 3600, at: 300 * 60) == [.sessionReset])
        #expect(try kinds(shift: 10 * 3600, at: 300 * 60 + 1).isEmpty)
    }

    @Test func nilWindowMinutesPrimaryWithSecondaryIsSession() throws {
        let element = """
        {"provider": "claude", "usage": {
          "primary": {"usedPercent": 82, "resetsAt": "\(iso(fixtureTime.addingTimeInterval(34 * 60)))"},
          "secondary": {"usedPercent": 10, "resetsAt": "\(iso(fixtureTime.addingTimeInterval(86_400)))", "windowMinutes": 10080}}}
        """
        let snapshot = try makeSnapshot(elements: [element], at: fixtureTime)
        #expect(candidates(snapshot).map(\.event.key) == ["claude.session.session.threshold.80.2026102820"])
        let claude = try #require(AlertRules.observations(in: snapshot)["claude"])
        #expect(claude.windowMinutes == nil)
    }

    @Test func nilWindowMinutesPrimaryAloneGetsWeeklyRules() throws {
        let element = """
        {"provider": "cursor", "rateWindowLabels": {"primary": "Total"},
         "pace": {"primary": {"deltaPercent": 12, "expectedUsedPercent": 83, "willLastToReset": true, "stage": "ahead", "summary": ""}},
         "usage": {"primary": {"usedPercent": 95, "resetsAt": "2026-11-01T00:00:00Z"}}}
        """
        let snapshot = try makeSnapshot(elements: [element], at: fixtureTime)
        let found = candidates(snapshot)
        #expect(found.map(\.event.key) == ["cursor.primary.weekly.deficit.2026110100"])
        #expect(found.first?.event.title == "Cursor total")
        #expect(AlertRules.observations(in: snapshot).isEmpty)
    }

    @Test func localPaceNeedsTimeRemaining() {
        #expect(LocalPace.estimate(RateWindow(usedPercent: 40, resetsAt: fixtureTime, windowMinutes: 10080), now: fixtureTime) == nil)
    }

    @Test func zeroEtaLeavesOutRunsOutSuffix() throws {
        let element = """
        {"provider": "claude",
         "pace": {"secondary": {"deltaPercent": 30, "expectedUsedPercent": 70, "etaSeconds": 0, "willLastToReset": false, "stage": "farAhead", "summary": ""}},
         "usage": {
          "primary": {"usedPercent": 10, "resetsAt": "\(iso(fixtureTime.addingTimeInterval(3600)))", "windowMinutes": 300},
          "secondary": {"usedPercent": 100, "resetsAt": "\(iso(fixtureTime.addingTimeInterval(86_400)))", "windowMinutes": 10080},
          "extraRateWindows": [{"id": "claude-weekly-scoped-fable", "title": "Fable only",
            "window": {"usedPercent": 100, "resetsAt": "\(iso(fixtureTime.addingTimeInterval(302_400)))", "windowMinutes": 10080}}]}}
        """
        let found = candidates(try makeSnapshot(elements: [element], at: fixtureTime))
        let deficits = found.filter { $0.event.kind == .weeklyDeficit }.map(\.event.body)
        #expect(deficits == ["30% ahead of pace", "50% ahead of pace"])
    }
}
