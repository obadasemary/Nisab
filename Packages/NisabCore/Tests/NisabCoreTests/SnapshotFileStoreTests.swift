import Foundation
import Testing
@testable import NisabCore

@Suite struct SnapshotFileStoreTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000.125)
    private let directory = FileManager.default.temporaryDirectory.appendingPathComponent("SnapshotFileStoreTests-\(UUID().uuidString)")
    private var url: URL { directory.appendingPathComponent("nested/snapshot.json") }

    @Test func roundTripCreatesParentAndCarriesVersion() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SnapshotFileStore(url: url)
        let snapshot = try snapshot(at: now)
        try store.save(snapshot)
        #expect(store.load() == snapshot)
        let json = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        #expect(json["formatVersion"] as? Int == 1)
        #if os(iOS)
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        #expect(attributes[.protectionKey] as? FileProtectionType == .completeUntilFirstUserAuthentication)
        #endif
    }

    @Test func unreadableFilesLoadNil() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SnapshotFileStore(url: url)
        #expect(store.load() == nil)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        for data in [Data(), Data("corrupt".utf8), Data("{}".utf8)] {
            try data.write(to: url)
            #expect(store.load() == nil)
        }
        try store.save(snapshot(at: now))
        var json = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        json["formatVersion"] = 2
        try JSONSerialization.data(withJSONObject: json).write(to: url)
        #expect(store.load() == nil)
    }

    @Test func latestSaveWinsAndDeleteIsRepeatable() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SnapshotFileStore(url: url)
        try store.save(snapshot(at: now))
        let older = try snapshot(at: now.addingTimeInterval(-1))
        try SnapshotFileStore(url: url).save(older)
        #expect(store.load() == older)
        try store.delete()
        #expect(store.load() == nil)
        try store.delete()
    }

    @Test func concurrentWritersNeverExposePartialSnapshots() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        try SnapshotFileStore(url: url).save(snapshot(at: now))
        let snapshots = try (1...40).map { try snapshot(at: now.addingTimeInterval(Double($0))) }
        let fileURL = url
        try await withThrowingTaskGroup(of: Void.self) { group in
            for snapshot in snapshots {
                group.addTask {
                    let store = SnapshotFileStore(url: fileURL)
                    try store.save(snapshot)
                    let loaded = try #require(store.load())
                    #expect(snapshots.contains(loaded))
                }
            }
            try await group.waitForAll()
        }
        let last = try #require(SnapshotFileStore(url: url).load())
        #expect(snapshots.contains(last))
    }

    private func snapshot(at date: Date) throws -> UsageSnapshot {
        try UsageSnapshot(generatedAt: date, cliVersion: "1", macName: "Mac", usageJSON: Data("[{\"provider\":\"claude\",\"usage\":{}}]".utf8))
    }
}
