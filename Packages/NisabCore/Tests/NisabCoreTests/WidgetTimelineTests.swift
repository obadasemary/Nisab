import Foundation
import Testing
@testable import NisabCore

@Suite struct WidgetTimelineTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func missingSnapshotOnlySchedulesNow() {
        let timeline = WidgetTimeline(snapshot: nil, now: now)
        #expect(timeline.dates == [now])
        #expect(timeline.nextFetchDate == now.addingTimeInterval(1800))
    }

    @Test func cadenceBoundariesAndFreshness() throws {
        let snapshot = try snapshot("[]")
        let timeline = WidgetTimeline(snapshot: snapshot, now: now)
        #expect(timeline.dates.first == now)
        #expect(timeline.dates.last == now.addingTimeInterval(43_200))
        for offset in stride(from: 300, through: 3600, by: 300) {
            #expect(timeline.dates.contains(now.addingTimeInterval(Double(offset))))
        }
        for offset in stride(from: 5400, through: 43_200, by: 1800) {
            #expect(timeline.dates.contains(now.addingTimeInterval(Double(offset))))
        }
        let staleDate = try #require(timeline.dates.first { Freshness.isStale(generatedAt: now, now: $0) })
        #expect(Freshness.isStale(generatedAt: now, now: staleDate))
        #expect(!Freshness.isStale(generatedAt: now, now: Date(timeIntervalSinceReferenceDate: staleDate.timeIntervalSinceReferenceDate.nextDown)))
        #expect(timeline.nextFetchDate == now.addingTimeInterval(1800))
        #expect(timeline.dates.count <= 60)
        #expect(zip(timeline.dates, timeline.dates.dropFirst()).allSatisfy { $0 < $1 })
    }

    @Test func resetsOnlyForShownProvidersAndWindows() throws {
        let snapshot = try snapshot("""
        [{"provider":"claude","usage":{"primary":{"usedPercent":1,"resetsAt":"2027-01-15T08:01:00Z"},
        "secondary":{"usedPercent":2,"resetsAt":"2027-01-15T08:02:00Z"},
        "extraRateWindows":[{"id":"extra","title":"Extra","window":{"usedPercent":3,"resetsAt":"2027-01-15T08:03:00Z"}}]}},
        {"provider":"codex","usage":{"primary":{"usedPercent":4,"resetsAt":"2027-01-15T08:04:00Z"}}}]
        """)
        let timeline = WidgetTimeline(snapshot: snapshot, providerIdentifiers: ["claude", "missing", "claude"], now: now)
        #expect(timeline.dates.contains(now.addingTimeInterval(60)))
        #expect(timeline.dates.contains(now.addingTimeInterval(120)))
        #expect(!timeline.dates.contains(now.addingTimeInterval(180)))
        #expect(!timeline.dates.contains(now.addingTimeInterval(240)))
    }

    @Test func detailedSchedulesExtraResets() throws {
        let snapshot = try snapshot("""
        [{"provider":"claude","usage":{"primary":{"usedPercent":1},
        "extraRateWindows":[{"id":"extra","title":"Extra","window":{"usedPercent":3,"resetsAt":"2027-01-15T08:03:00Z"}}]}}]
        """)
        let extraReset = now.addingTimeInterval(180)
        #expect(WidgetTimeline(snapshot: snapshot, isDetailed: true, now: now).dates.contains(extraReset))
        #expect(!WidgetTimeline(snapshot: snapshot, now: now).dates.contains(extraReset))
    }

    @Test func oldReadingAndOutOfRangeResetsAddNoDates() throws {
        let snapshot = try snapshot("""
        [{"provider":"claude","usage":{"primary":{"usedPercent":1,"resetsAt":"2027-01-15T07:59:00Z"},
        "secondary":{"usedPercent":2,"resetsAt":"2027-01-16T08:00:00Z"}}}]
        """, generatedAt: now.addingTimeInterval(-1000))
        let timeline = WidgetTimeline(snapshot: snapshot, now: now)
        #expect(timeline.dates.count == 35)
        #expect(timeline.dates.allSatisfy { $0 >= now && $0 <= now.addingTimeInterval(43_200) })
    }

    private func snapshot(_ json: String, generatedAt: Date? = nil) throws -> UsageSnapshot {
        try UsageSnapshot(generatedAt: generatedAt ?? now, cliVersion: "1", macName: "Mac", usageJSON: Data(json.utf8))
    }
}
