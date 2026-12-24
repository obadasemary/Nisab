import Foundation
import Testing
@testable import NisabCore

@Suite struct QuotaPaceTests {
    typealias WindowSpec = (used: Double, resetsAt: Date, minutes: Int)

    static let now = Date(timeIntervalSince1970: 1_800_000_000)

    static func iso(_ date: Date) -> String {
        ISO8601DateFormatter().string(from: date)
    }

    static func windowJSON(_ spec: WindowSpec?) -> String {
        guard let spec else { return "null" }
        return #"{"usedPercent": \#(spec.used), "resetsAt": "\#(iso(spec.resetsAt))", "windowMinutes": \#(spec.minutes)}"#
    }

    static func usage(
        provider: String = "claude",
        primary: WindowSpec? = nil,
        secondary: WindowSpec? = nil,
        labels: (String, String)? = nil
    ) throws -> ProviderUsage {
        let labelJSON = labels.map { #", "rateWindowLabels": {"primary": "\#($0.0)", "secondary": "\#($0.1)"}"# } ?? ""
        let json = """
        [{"provider": "\(provider)", "usage": {"primary": \(windowJSON(primary)), "secondary": \(windowJSON(secondary))}\(labelJSON)}]
        """
        let decoded = try #require(CodexBarUsageDecoder.decode(Data(json.utf8)).first)
        try #require(decoded.error == nil)
        return decoded
    }

    static func point(
        _ provider: String = "claude",
        at date: Date,
        session: Double? = nil,
        weekly: Double? = nil
    ) -> HistoryPoint {
        HistoryPoint(provider: provider, capturedAt: date, sessionUsed: session, weeklyUsed: weekly)
    }

    static func minutes(_ value: Double) -> TimeInterval { value * 60 }

    @Test func sessionAndWeeklySeriesCarryHistoryThenLiveSample() throws {
        let now = Self.now
        let usage = try Self.usage(
            primary: (36, now.addingTimeInterval(Self.minutes(60)), 300),
            secondary: (50, now.addingTimeInterval(86_400), 10_080)
        )
        let history = [
            Self.point(at: now.addingTimeInterval(-Self.minutes(60)), session: 30, weekly: 40),
            Self.point(at: now.addingTimeInterval(-Self.minutes(180)), session: 10, weekly: 20),
            Self.point(at: now.addingTimeInterval(-Self.minutes(120)), session: 20, weekly: 30)
        ]
        let series = QuotaPace.series(usage: usage, history: history, capturedAt: now)
        #expect(series.map(\.kind) == [.primary, .secondary])
        let session = series[0]
        #expect(session.label == "Session")
        #expect(session.samples.map(\.usedPercent) == [10, 20, 30, 36])
        #expect(session.start == now.addingTimeInterval(Self.minutes(60) - Self.minutes(300)))
        #expect(session.end == now.addingTimeInterval(Self.minutes(60)))
        #expect(session.latest == QuotaPaceSeries.Sample(date: now, usedPercent: 36))
        #expect(series[1].label == "Weekly")
        #expect(series[1].samples.map(\.usedPercent) == [20, 30, 40, 50])
    }

    @Test func pointsBeforeWindowStartAreDropped() throws {
        let now = Self.now
        let resetsAt = now.addingTimeInterval(Self.minutes(120))
        let start = resetsAt.addingTimeInterval(-Self.minutes(300))
        let usage = try Self.usage(primary: (40, resetsAt, 300))
        let history = [
            Self.point(at: start.addingTimeInterval(-1), session: 5),
            Self.point(at: start, session: 10)
        ]
        let series = QuotaPace.series(usage: usage, history: history, capturedAt: now)
        #expect(series.count == 1)
        #expect(series[0].samples.map(\.usedPercent) == [10, 40])
    }

    @Test func idleCodexSessionGivesNoSessionSeries() throws {
        let now = Self.now
        let usage = try Self.usage(
            provider: "codex",
            primary: (0, now.addingTimeInterval(5 * 3600), 300),
            secondary: (30, now.addingTimeInterval(3 * 86_400), 10_080)
        )
        let history = (1...24).map {
            Self.point("codex", at: now.addingTimeInterval(-Double($0) * 3600), session: 20, weekly: 25)
        }
        let series = QuotaPace.series(usage: usage, history: history, capturedAt: now)
        #expect(series.map(\.kind) == [.secondary])
    }

    @Test func earlyResetDropsPreviousWindowPoints() throws {
        let now = Self.now
        let usage = try Self.usage(secondary: (2, now.addingTimeInterval(7 * 86_400), 10_080))
        let history = (1...5).map {
            Self.point(at: now.addingTimeInterval(-Double($0) * 86_400), weekly: 80 + Double($0))
        }
        #expect(QuotaPace.series(usage: usage, history: history, capturedAt: now).isEmpty)
    }

    @Test func cursorTotalWindowUsesItsLabel() throws {
        let usages = try CodexBarUsageDecoder.decode(Fixture.data("usage-2026-10-28.json"))
        let cursor = usages[2]
        let window = try #require(cursor.primary)
        let now = try #require(window.resetsAt).addingTimeInterval(-86_400)
        let history = [
            Self.point(cursor.provider, at: now.addingTimeInterval(-7200), session: 10),
            Self.point(cursor.provider, at: now.addingTimeInterval(-3600), session: 12)
        ]
        let series = QuotaPace.series(usage: cursor, history: history, capturedAt: now)
        #expect(series.count == 1)
        #expect(series[0].kind == .primary)
        #expect(series[0].label == "Total")
        #expect(series[0].end.timeIntervalSince(series[0].start) == 44_640 * 60)
    }

    @Test func otherProviderAndDuplicateTimesAreIgnored() throws {
        let now = Self.now
        let usage = try Self.usage(primary: (50, now.addingTimeInterval(Self.minutes(60)), 300))
        let t = now.addingTimeInterval(-Self.minutes(60))
        let history = [
            Self.point("codex", at: now.addingTimeInterval(-Self.minutes(90)), session: 99),
            Self.point(at: t, session: 30),
            Self.point(at: t, session: 31)
        ]
        let series = QuotaPace.series(usage: usage, history: history, capturedAt: now)
        #expect(series[0].samples.count == 2)
        #expect(series[0].samples.map(\.date) == [t, now])
        #expect(series[0].samples[0].usedPercent == 31)
    }

    @Test func pointsWithoutAValueForTheWindowAreIgnored() throws {
        let now = Self.now
        let usage = try Self.usage(primary: (50, now.addingTimeInterval(Self.minutes(60)), 300))
        let history = [
            Self.point(at: now.addingTimeInterval(-Self.minutes(90)), session: nil, weekly: 10),
            Self.point(at: now.addingTimeInterval(-Self.minutes(60)), session: 30)
        ]
        let series = QuotaPace.series(usage: usage, history: history, capturedAt: now)
        #expect(series[0].samples.map(\.usedPercent) == [30, 50])
    }

    @Test func usedPercentIsClamped() throws {
        let now = Self.now
        let usage = try Self.usage(primary: (130, now.addingTimeInterval(Self.minutes(60)), 300))
        let history = [Self.point(at: now.addingTimeInterval(-Self.minutes(60)), session: -5)]
        let series = QuotaPace.series(usage: usage, history: history, capturedAt: now)
        #expect(series[0].samples.map(\.usedPercent) == [0, 100])
    }

    @Test func errorProviderGivesNoSeries() throws {
        let json = #"[{"provider": "claude", "error": {"message": "boom"}}]"#
        let usage = try #require(CodexBarUsageDecoder.decode(Data(json.utf8)).first)
        #expect(usage.error != nil)
        let history = [Self.point(at: Self.now.addingTimeInterval(-3600), session: 10)]
        #expect(QuotaPace.series(usage: usage, history: history, capturedAt: Self.now).isEmpty)
    }

    @Test func missingResetsAtGivesNoSeries() throws {
        let json = #"[{"provider": "claude", "usage": {"primary": {"usedPercent": 10, "windowMinutes": 300}}}]"#
        let usage = try #require(CodexBarUsageDecoder.decode(Data(json.utf8)).first)
        try #require(usage.error == nil)
        let history = [Self.point(at: Self.now.addingTimeInterval(-3600), session: 5)]
        #expect(QuotaPace.series(usage: usage, history: history, capturedAt: Self.now).isEmpty)
        #expect(QuotaPace.historyStart(for: usage) == nil)
    }

    @Test func nonPositiveWindowMinutesGivesNoSeries() throws {
        let now = Self.now
        let usage = try Self.usage(primary: (10, now.addingTimeInterval(3600), 0))
        let history = [Self.point(at: now.addingTimeInterval(-3600), session: 5)]
        #expect(QuotaPace.series(usage: usage, history: history, capturedAt: now).isEmpty)
        #expect(QuotaPace.historyStart(for: usage) == nil)
    }

    @Test func expectedPercentIsLinearAndClamped() throws {
        let now = Self.now
        let usage = try Self.usage(primary: (30, now.addingTimeInterval(Self.minutes(150)), 300))
        let history = [Self.point(at: now.addingTimeInterval(-Self.minutes(60)), session: 20)]
        let series = try #require(QuotaPace.series(usage: usage, history: history, capturedAt: now).first)
        #expect(series.expectedPercent(at: series.start) == 0)
        #expect(series.expectedPercent(at: series.start.addingTimeInterval(Self.minutes(150))) == 50)
        #expect(series.expectedPercent(at: series.end) == 100)
        #expect(series.expectedPercent(at: series.start.addingTimeInterval(-60)) == 0)
        #expect(series.expectedPercent(at: series.end.addingTimeInterval(60)) == 100)
    }

    @Test func historyStartIsEarliestWindowStart() throws {
        let usages = try CodexBarUsageDecoder.decode(Fixture.data("usage-2026-10-28.json"))
        let claude = usages[0]
        let weekly = try #require(claude.secondary)
        let expected = try #require(weekly.resetsAt).addingTimeInterval(-10_080 * 60)
        #expect(QuotaPace.historyStart(for: claude) == expected)

        let failed = ProviderUsage.errorCard(provider: "claude", message: "boom")
        #expect(QuotaPace.historyStart(for: failed) == nil)
    }

    @Test func pointsAtOrAfterLiveCaptureAreExcluded() throws {
        let now = Self.now
        let usage = try Self.usage(primary: (50, now.addingTimeInterval(Self.minutes(60)), 300))
        let history = [
            Self.point(at: now.addingTimeInterval(-Self.minutes(30)), session: 20),
            Self.point(at: now, session: 77),
            Self.point(at: now.addingTimeInterval(Self.minutes(10)), session: 88)
        ]
        let series = QuotaPace.series(usage: usage, history: history, capturedAt: now)
        #expect(series[0].samples.map(\.usedPercent) == [20, 50])
    }

    @Test func windowEndedBeforeCaptureGivesNoSeries() throws {
        let now = Self.now
        let usage = try Self.usage(primary: (50, now.addingTimeInterval(-Self.minutes(5)), 300))
        let history = [Self.point(at: now.addingTimeInterval(-Self.minutes(60)), session: 20)]
        #expect(QuotaPace.series(usage: usage, history: history, capturedAt: now).isEmpty)
    }

    @Test func errorWithValidWindowsStillGivesNoSeries() throws {
        let now = Self.now
        let window = RateWindow(usedPercent: 40, resetsAt: now.addingTimeInterval(3600), windowMinutes: 300)
        let usage = ProviderUsage(
            provider: "claude", source: nil, updatedAt: nil, error: "boom",
            primary: window, secondary: window, extraRateWindows: [],
            primaryLabel: "Session", secondaryLabel: "Weekly",
            primaryPace: nil, secondaryPace: nil, identity: nil,
            subscriptionRenewsAt: nil, details: [], resetCredits: nil
        )
        let history = [Self.point(at: now.addingTimeInterval(-3600), session: 10, weekly: 10)]
        #expect(QuotaPace.series(usage: usage, history: history, capturedAt: now).isEmpty)
        #expect(QuotaPace.historyStart(for: usage) == nil)
    }
}
