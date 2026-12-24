import Foundation
import NisabCore
import SwiftData
import Testing
@testable import Nisab

@MainActor
@Suite struct StoreMigrationTests {
    @Test func existingStoreGainsCostHistoryWithoutLosingRows() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("migration-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("Nisab.store")
        let generatedAt = Date(timeIntervalSince1970: 1_793_000_000)

        do {
            let oldSchema = Schema([CachedSnapshot.self, CachedHeartbeat.self])
            let container = try ModelContainer(
                for: oldSchema,
                configurations: ModelConfiguration(schema: oldSchema, url: url, cloudKitDatabase: .none)
            )
            let snapshot = try UsageSnapshot(generatedAt: generatedAt, cliVersion: "0.14.0", macName: "Studio", usageJSON: Data("[]".utf8))
            container.mainContext.insert(CachedSnapshot(snapshot))
            try container.mainContext.save()
        }

        let newSchema = Schema([CachedSnapshot.self, CachedHeartbeat.self, CachedCostHistory.self])
        let container = try ModelContainer(
            for: newSchema,
            configurations: ModelConfiguration(schema: newSchema, url: url, cloudKitDatabase: .none)
        )
        let rows = try container.mainContext.fetch(FetchDescriptor<CachedSnapshot>())
        #expect(rows.map(\.generatedAt) == [generatedAt])

        let cost = ProviderCost(provider: "claude", historyDays: 365, daily: [])
        let history = CostHistory(cost: cost, capturedAt: generatedAt, timeZone: .gmt)
        container.mainContext.insert(try CachedCostHistory(history))
        try container.mainContext.save()
        #expect(try container.mainContext.fetchCount(FetchDescriptor<CachedCostHistory>()) == 1)
    }

    @Test func existingStoreGainsHistoryWithoutLosingRows() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("migration-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("Nisab.store")
        let generatedAt = Date(timeIntervalSince1970: 1_793_000_000)

        do {
            let oldSchema = Schema([CachedSnapshot.self, CachedHeartbeat.self, CachedCostHistory.self, CachedAlert.self, CachedAlertSettings.self])
            let container = try ModelContainer(
                for: oldSchema,
                configurations: ModelConfiguration(schema: oldSchema, url: url, cloudKitDatabase: .none)
            )
            let snapshot = try UsageSnapshot(generatedAt: generatedAt, cliVersion: "0.14.0", macName: "Studio", usageJSON: Data("[]".utf8))
            container.mainContext.insert(CachedSnapshot(snapshot))
            try container.mainContext.save()
        }

        let newSchema = NisabApp.schema
        let container = try ModelContainer(
            for: newSchema,
            configurations: ModelConfiguration(schema: newSchema, url: url, cloudKitDatabase: .none)
        )
        let rows = try container.mainContext.fetch(FetchDescriptor<CachedSnapshot>())
        #expect(rows.map(\.generatedAt) == [generatedAt])

        let point = HistoryPoint(provider: "claude", capturedAt: generatedAt, sessionUsed: 10, weeklyUsed: 20)
        container.mainContext.insert(try CachedHistory(provider: "claude", coveredFrom: generatedAt, points: [point]))
        try container.mainContext.save()
        let stored = try container.mainContext.fetch(FetchDescriptor<CachedHistory>())
        #expect(try stored.map { try $0.points() } == [[point]])
    }

    @Test func existingStoreSeedsLastHealthyReadingFromCachedSnapshot() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("migration-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("Nisab.store")
        let generatedAt = Date(timeIntervalSince1970: 1_793_000_000)
        let json = Data(#"[{"provider":"cursor","usage":{"primary":{"usedPercent":42}}}]"#.utf8)
        let snapshot = try UsageSnapshot(generatedAt: generatedAt, cliVersion: "0.14.0", macName: "Studio", usageJSON: json)

        do {
            let oldSchema = Schema([
                CachedSnapshot.self, CachedHeartbeat.self, CachedCostHistory.self, CachedAlert.self, CachedAlertSettings.self, CachedHistory.self,
            ])
            let container = try ModelContainer(
                for: oldSchema,
                configurations: ModelConfiguration(schema: oldSchema, url: url, cloudKitDatabase: .none)
            )
            container.mainContext.insert(CachedSnapshot(snapshot))
            try container.mainContext.save()
        }

        let newSchema = NisabApp.schema
        let container = try ModelContainer(
            for: newSchema,
            configurations: ModelConfiguration(schema: newSchema, url: url, cloudKitDatabase: .none)
        )
        let repository = SnapshotRepository(store: FakeCloudStore(), context: container.mainContext)
        #expect(repository.snapshot == snapshot)
        let rows = try ModelContext(container).fetch(FetchDescriptor<CachedProviderReading>())
        #expect(rows.map(\.provider) == ["cursor"])
        #expect(rows.map(\.observedAt) == [generatedAt])
        #expect(try rows.map { try $0.reading().usage } == snapshot.providers)
    }
}
