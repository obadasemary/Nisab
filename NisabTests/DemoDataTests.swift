import CloudKit
import Foundation
import NisabCore
import SwiftData
import Testing
@testable import Nisab

@MainActor
@Suite struct DemoDataTests {
    private let now = Date(timeIntervalSince1970: 1_798_113_600)

    private func calendar(_ zone: String = "UTC") throws -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: zone))
        return calendar
    }

    @Test func repositoriesLoad() async throws {
        let data = DemoData(now: now, calendar: try calendar())
        let container = try ModelContainer(
            for: NisabApp.schema,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        let store = DemoCloudStore(data: data)
        let capture = now
        let snapshot = SnapshotRepository(store: store, context: container.mainContext, now: { capture })
        let costs = CostRepository(store: store, context: container.mainContext, now: { capture })
        let history = HistoryRepository(store: store, context: container.mainContext, now: { capture })
        let suite = "demo-tests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let alerts = AlertsRepository(
            store: DemoAlertStore(data: data), context: container.mainContext, defaults: defaults, now: { capture }
        )
        await snapshot.refresh()
        await costs.refresh(providers: data.snapshot.providers.map(\.provider))
        await history.refresh(usages: data.snapshot.providers)
        await alerts.refresh()
        #expect(snapshot.state == .loaded)
        #expect(!snapshot.isStale)
        #expect(snapshot.heartbeat == data.heartbeat)
        #expect(costs.histories.count == 3)
        #expect(costs.errorMessage == nil)
        #expect(history.lastFetchAt == now)
        #expect(history.points.count == 3)
        #expect(alerts.lastError == nil)
        #expect(alerts.days.flatMap(\.events).count == data.alerts.count)
        #expect(alerts.settings == data.settings)
    }

    @Test(arguments: [
        ("2026-12-19T00:00:01Z", "UTC"),
        ("2026-03-08T07:00:01Z", "America/New_York"),
        ("2024-02-29T12:00:00Z", "Pacific/Kiritimati"),
        ("2026-11-01T06:00:01Z", "America/New_York")
    ])
    func deterministicAndCalendarSafe(instant: String, zone: String) throws {
        let date = try #require(ISO8601DateFormatter().date(from: instant))
        let calendar = try calendar(zone)
        let english = Locale(identifier: "en_US")
        let data = DemoData(now: date, calendar: calendar, locale: english)
        let again = DemoData(now: date, calendar: calendar, locale: english)
        #expect(data.snapshot == again.snapshot)
        #expect(data.history == again.history)
        #expect(data.costs == again.costs)
        #expect(data.alerts == again.alerts)
        #expect(data.settings == again.settings)
        #expect(data.heartbeat == again.heartbeat)
        #expect(data.snapshot.generatedAt == date)
        #expect(data.heartbeat.lastSeenAt == date)
        #expect(data.snapshot.macName == "Sample Mac")
        #expect(data.heartbeat.macName == "Sample Mac")
        #expect(data.snapshot.providers.map(\.provider) == ["codex", "claude", "cursor"])
        for provider in data.snapshot.providers {
            #expect(provider.error == nil)
            let primary = try #require(provider.primary)
            let secondary = try #require(provider.secondary)
            #expect(try #require(primary.resetsAt) > date)
            #expect(try #require(secondary.resetsAt) > date)
            let points = data.history.filter { $0.provider == provider.provider }
            #expect(points.last?.capturedAt == date)
            #expect(points.last?.sessionUsed == primary.usedPercent)
            #expect(points.last?.weeklyUsed == secondary.usedPercent)
            let start = try #require(secondary.resetsAt).addingTimeInterval(-Double(try #require(secondary.windowMinutes)) * 60)
            #expect(try #require(points.first).capturedAt <= start)
            let weekly = points.compactMap(\.weeklyUsed)
            let session = points.compactMap(\.sessionUsed)
            #expect(weekly == weekly.sorted())
            #expect(session == session.sorted())
            #expect(session.first == 0)
            #expect(weekly.first == 0)
            #expect(provider.secondaryPace == LocalPace.estimate(secondary, now: date))
        }
        try checkCosts(data, date: date, calendar: calendar)
        let text = try #require(String(data: data.snapshot.usageJSON, encoding: .utf8)) + String(describing: data.alerts)
        #expect(!text.contains("@"))
        #expect(!text.contains("/Users/"))
        #expect(data.alerts.count >= 3)
        for alert in data.alerts {
            #expect(alert.firedAt <= date)
            #expect(alert.firedAt > date.addingTimeInterval(-90 * 86400))
            #expect(AlertKey.parse(alert.key)?.rule == alert.kind)
            let reset = try #require(alert.windowResetsAt)
            #expect(alert.key == AlertKey.make(
                provider: alert.provider, window: "session", rule: .sessionThreshold,
                threshold: Int(alert.threshold), resetsAt: reset
            ))
            #expect(alert.title == alert.provider.capitalized + " session")
            #expect(alert.body == "\(Int(alert.threshold))% used — \(CountdownFormatter.resets(reset, now: alert.firedAt, locale: english))")
        }
    }

    private func checkCosts(_ data: DemoData, date: Date, calendar: Calendar) throws {
        for history in data.costs {
            let days = history.cost.daily
            #expect(days.count == 365)
            #expect(Set(days.map(\.date)).count == 365)
            #expect(days.last?.date == history.calendar.dayKey(for: date))
            for (index, day) in days.enumerated() {
                let expected = try #require(calendar.date(byAdding: .day, value: index - 364, to: calendar.startOfDay(for: date)))
                #expect(day.date == history.calendar.dayKey(for: expected))
                #expect(day.totalTokens == day.modelBreakdowns.reduce(0) { $0 + ($1.totalTokens ?? 0) })
                #expect(abs((day.totalCost ?? 0) - day.modelBreakdowns.reduce(0) { $0 + ($1.cost ?? 0) }) < 0.000001)
            }
            #expect(days.contains { $0.totalTokens == 0 })
            #expect(Set(days.compactMap(\.totalTokens)).count > 20)
            #expect(Set(days.flatMap(\.modelBreakdowns).map(\.modelName)).count > 1)
            #expect(history.cost.totals?.totalTokens == days.reduce(0) { $0 + ($1.totalTokens ?? 0) })
            #expect(abs((history.cost.totals?.totalCost ?? 0) - days.reduce(0) { $0 + ($1.totalCost ?? 0) }) < 0.000001)
            let text = try #require(String(data: history.encoded(), encoding: .utf8))
            #expect(!text.contains("@"))
            #expect(!text.contains("/Users/"))
        }
    }

    @Test func cloudFiltersAndMutations() async throws {
        let data = DemoData(now: now, calendar: try calendar())
        let store = DemoCloudStore(data: data)
        #expect(try await store.fetch(recordName: "missing") == nil)
        let cutoff = data.history[data.history.count / 2].capturedAt
        let records = try await store.fetchHistory(provider: "claude", newerThan: cutoff)
        #expect(records.count == data.history.filter { $0.provider == "claude" && $0.capturedAt > cutoff }.count)
        #expect(records.allSatisfy { $0["provider"] as? String == "claude" && ($0["capturedAt"] as? Date ?? .distantPast) > cutoff })
        #expect(try await store.fetchHistory(provider: "unknown", newerThan: .distantPast).isEmpty)
        let oldNames = try await store.historyRecordNames(olderThan: cutoff)
        #expect(Set(oldNames) == Set(data.history.filter { $0.capturedAt < cutoff }.map(\.recordName)))
        let custom = CKRecord(recordType: "Sample", recordID: CKRecord.ID(recordName: "custom"))
        try await store.save([custom])
        #expect(try await store.fetch(recordName: "custom") != nil)
        try await store.delete(recordNames: ["custom"] + oldNames)
        #expect(try await store.fetch(recordName: "custom") == nil)
        #expect(try await store.historyRecordNames(olderThan: cutoff).isEmpty)
    }

    @Test func alertFiltersSettingsAndSubscriptions() async throws {
        let data = DemoData(now: now, calendar: try calendar())
        let store = DemoAlertStore(data: data)
        var settings = data.settings
        settings.sessionThresholds = [50, 90]
        try await store.save([CloudRecords.record(settings)])
        let saved = try #require(try await store.fetch(recordName: CloudRecords.AlertSettings.recordName))
        #expect(CloudRecords.alertSettings(from: saved) == settings)
        let fresh = DemoAlertStore(data: data)
        let initial = try #require(try await fresh.fetch(recordName: CloudRecords.AlertSettings.recordName))
        #expect(CloudRecords.alertSettings(from: initial) == data.settings)
        let cutoff = try #require(data.alerts.first).firedAt
        let records = try await store.fetchAlerts(firedAfter: cutoff)
        #expect(records.count == data.alerts.filter { $0.firedAt > cutoff }.count)
        let names = data.alerts.map { CloudRecords.Alert.prefix + $0.key }
        #expect(try await store.existingRecordNames(among: names + ["missing"]) == Set(names))
        #expect(try await store.recordNames(ofType: "unknown", firedBefore: now).isEmpty)
        let old = try await store.recordNames(ofType: CloudRecords.Alert.type, firedBefore: cutoff)
        #expect(Set(old) == Set(data.alerts.filter { $0.firedAt < cutoff }.map { CloudRecords.Alert.prefix + $0.key }))
        try await store.delete(recordNames: names)
        #expect(try await store.fetchAlerts(firedAfter: .distantPast).isEmpty)
        #expect(try await store.fetch(recordName: names[0]) == nil)
        try await store.save([CloudRecords.record(data.alerts[0])])
        #expect(try await store.existingRecordNames(among: names).count == 1)
        try await store.saveSubscription(CKDatabaseSubscription(subscriptionID: "sample"))
        #expect(try await store.fetch(recordName: "sample") == nil)
    }

    @Test func sampleFeedsPresentationModels() throws {
        let data = DemoData(now: now, calendar: try calendar())
        let heatmap = TokenHeatmap(histories: data.costs, now: now)
        #expect(!heatmap.isEmpty)
        #expect(heatmap.activeDays > 300)
        let month = MonthlySpend(histories: data.costs, now: now)
        #expect(!month.isEmpty)
        #expect(month.spent > 0)
        #expect(month.projected != nil)
        let overview = CostOverview(histories: data.costs, now: now)
        let tab = CostTabModel(overview: overview, staleMessage: nil, errorMessage: nil)
        #expect(!tab.isEmpty)
        #expect(tab.shares.count == 3)
        #expect(tab.models.count > 1)
        for usage in data.snapshot.providers {
            let card = ProviderCardModel(usage, now: now)
            #expect(card.failure == nil)
            #expect(card.rows.count == 2)
            #expect(card.pace != nil)
            let detail = ProviderDetailModel(usage, now: now)
            #expect(detail.windows.count == 2)
            let cost = try #require(data.costs.first { $0.provider == usage.provider })
            let costDetail = try #require(ProviderCostDetailModel(history: cost, usage: usage, staleMessage: nil, now: now))
            #expect(!costDetail.daily.isEmpty)
            #expect(costDetail.topModel != nil)
            #expect(costDetail.windows.count == 4)
            let series = QuotaPace.series(usage: usage, history: data.history, capturedAt: now)
            #expect(series.count == 2)
            #expect(series.allSatisfy { $0.samples.count > 2 && $0.latest.date == now })
        }
    }

    @Test func costSaveAndDelete() async throws {
        let data = DemoData(now: now, calendar: try calendar())
        let store = DemoCloudStore(data: data)
        let original = try #require(try await store.fetch(recordName: "cost-codex"))
        let destination = DemoCloudStore(data: data)
        try await destination.save([original])
        let saved = try #require(try await destination.fetch(recordName: "cost-codex"))
        #expect(try CloudRecords.costHistory(from: saved) == data.costs[0])
        let url = try #require((saved["costJSON"] as? CKAsset)?.fileURL)
        try FileManager.default.removeItem(at: url)
        let recovered = try #require(try await destination.fetch(recordName: "cost-codex"))
        #expect(try CloudRecords.costHistory(from: recovered) == data.costs[0])
        for cost in data.costs {
            let record = try #require(try await store.fetch(recordName: CloudRecords.CostHistory.recordName(provider: cost.provider)))
            #expect(try CloudRecords.costHistory(from: record) == cost)
        }
        try await destination.delete(recordNames: ["cost-codex"])
        #expect(try await destination.fetch(recordName: "cost-codex") == nil)
    }

    @Test func costAssetsReuseRecoverAndDisappear() async throws {
        let data = DemoData(now: now, calendar: try calendar())
        var store: DemoCloudStore? = DemoCloudStore(data: data)
        weak let weakStore = store
        let record = try #require(try await store?.fetch(recordName: "cost-codex"))
        let url = try #require((record["costJSON"] as? CKAsset)?.fileURL)
        #expect(try CloudRecords.costHistory(from: record) == data.costs[0])
        let repeated = try #require(try await store?.fetch(recordName: "cost-codex"))
        #expect((repeated["costJSON"] as? CKAsset)?.fileURL == url)
        #expect(try FileManager.default.contentsOfDirectory(atPath: url.deletingLastPathComponent().path).count == 1)
        let other = DemoCloudStore(data: data)
        let otherRecord = try #require(try await other.fetch(recordName: "cost-codex"))
        #expect((otherRecord["costJSON"] as? CKAsset)?.fileURL?.deletingLastPathComponent() != url.deletingLastPathComponent())
        try FileManager.default.removeItem(at: url.deletingLastPathComponent())
        let recovered = try #require(try await store?.fetch(recordName: "cost-codex"))
        #expect(try CloudRecords.costHistory(from: recovered) == data.costs[0])
        let recoveredURL = try #require((recovered["costJSON"] as? CKAsset)?.fileURL)
        store = nil
        #expect(weakStore == nil)
        #expect(!FileManager.default.fileExists(atPath: recoveredURL.deletingLastPathComponent().path))
    }
}
