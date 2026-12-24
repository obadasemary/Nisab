import Foundation
import NisabCore
import SwiftData
import Testing
@testable import Nisab

@MainActor
struct StoreUpgradeTests {
    @Test func phaseOneStoreOpensWithAlertModels() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "StoreUpgradeTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "Nisab.store")
        let generatedAt = Date(timeIntervalSince1970: 1_793_000_000)

        try writePhaseOneStore(at: url, generatedAt: generatedAt)

        let schema = NisabApp.schema
        let container = try ModelContainer(
            for: schema,
            configurations: ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
        )
        let context = container.mainContext
        let snapshots = try context.fetch(FetchDescriptor<CachedSnapshot>())
        let heartbeats = try context.fetch(FetchDescriptor<CachedHeartbeat>())
        #expect(snapshots.map(\.generatedAt) == [generatedAt])
        #expect(snapshots.map(\.macName) == ["Studio"])
        #expect(heartbeats.map(\.helperVersion) == ["0.1"])
        #expect(try context.fetchCount(FetchDescriptor<CachedAlert>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<CachedAlertSettings>()) == 0)
    }

    private func writePhaseOneStore(at url: URL, generatedAt: Date) throws {
        let schema = Schema([CachedSnapshot.self, CachedHeartbeat.self])
        let container = try ModelContainer(
            for: schema,
            configurations: ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
        )
        let context = ModelContext(container)
        let snapshot = try UsageSnapshot(generatedAt: generatedAt, cliVersion: "0.84.0", macName: "Studio", usageJSON: Data("[]".utf8))
        context.insert(CachedSnapshot(snapshot))
        context.insert(CachedHeartbeat(Heartbeat(lastSeenAt: generatedAt, macName: "Studio", helperVersion: "0.1", lastError: nil)))
        try context.save()
    }
}
