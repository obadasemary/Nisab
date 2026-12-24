import Foundation
import NisabCore
import Testing
@testable import Nisab

@Suite @MainActor
struct WidgetSnapshotPublisherTests {
    @Test func extraLimitChangeReloadsWidgets() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = SnapshotFileStore(url: directory.appending(path: "snapshot.json"))
        let reloads = CallCounter()
        let publisher = WidgetSnapshotPublisher(store: file, reload: { reloads.count += 1 })
        try file.save(reading(extra: 10, deficit: 7))

        publisher.save(try reading(extra: 11, deficit: 7))
        await publisher.finishPendingWork()
        #expect(reloads.count == 1)

        publisher.save(try reading(extra: 11, deficit: 8))
        await publisher.finishPendingWork()
        #expect(reloads.count == 2)
    }

    private func reading(extra: Int, deficit: Int) throws -> UsageSnapshot {
        try UsageSnapshot(generatedAt: WidgetTestData.now, cliVersion: "test", macName: "Example", usageJSON: Data("""
        [{"provider":"claude","pace":{"primary":{"deltaPercent":\(deficit),"expectedUsedPercent":30,"willLastToReset":false,"stage":"ahead","summary":""}},
        "usage":{"primary":{"usedPercent":32},"extraRateWindows":[{"id":"extra","title":"Extra","window":{"usedPercent":\(extra)}}]}}]
        """.utf8))
    }
}
