import CloudKit
import Foundation
import NisabCore
import Testing
@testable import Nisab

@MainActor @Suite(.endsAHang)
struct DeletionRetryTests {
    @Test(arguments: [false, true])
    func aRetryChecksEveryRecordFoundBefore(foundLate: Bool) async throws {
        let left = "history-left"
        let rig = try DeletionRig(names: foundLate ? [CloudRecords.Snapshot.recordName] : [CloudRecords.Snapshot.recordName, left])
        rig.erase.refuse([left])
        rig.erase.holdDeletes()
        let run = Task { await rig.app.deletion.confirmAndRun() }
        while !rig.erase.isHolding { await Task.yield() }
        rig.erase.add(left)
        rig.erase.releaseDeletes()
        await run.value
        #expect(rig.app.deletion.state == .failed(.unfinished))

        rig.erase.hideFromLists()
        let reopened = rig.makeApp()
        await reopened.deletion.confirmAndRun()
        #expect(reopened.deletion.state == .failed(.unfinished))
        #expect(rig.erase.names == [left])

        rig.erase.refuse([])
        await reopened.deletion.confirmAndRun()
        #expect(reopened.deletion.state == .deleted)
        #expect(rig.erase.names.isEmpty)
        #expect(reopened.log.names(for: "A").isEmpty)
    }

    @Test(arguments: [false, true])
    func aWidgetCopyThatCannotBeRemovedIsNotASuccess(isDamaged: Bool) async throws {
        let rig = try DeletionRig()
        if isDamaged { try Data("damaged".utf8).write(to: rig.widgetFile.url) }
        let folder = rig.widgetFile.url.deletingLastPathComponent().path
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder)
        await rig.app.deletion.confirmAndRun()
        #expect(rig.app.deletion.state == .failed(.unfinished))

        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder)
        await rig.app.deletion.confirmAndRun()
        #expect(rig.app.deletion.state == .deleted)
        #expect(!FileManager.default.fileExists(atPath: rig.widgetFile.url.path))
    }

    @Test func aWidgetReadingLoadedBeforeTheDeletionIsDropped() async throws {
        let rig = try DeletionRig()
        let gate = Gate()
        let old = try DeletionRig.snapshot(at: .now)
        let app = rig.makeApp { await gate.pass(); return old }
        let load = Task { await app.snapshots.loadWidgetReading() }
        await gate.waitUntilReached()
        try app.snapshots.forget()
        await gate.open()
        #expect(await load.value == nil)
    }

    @Test func aWidgetReadingLoadedDuringTheRemovalWaitsForIt() async throws {
        let rig = try DeletionRig()
        try rig.app.snapshots.forget()
        #expect(await rig.app.snapshots.loadWidgetReading() == nil)
    }
}

actor Gate {
    private var isOpen = false
    private var waiting: [CheckedContinuation<Void, Never>] = []
    private var arrivals: [CheckedContinuation<Void, Never>] = []

    func pass() async {
        guard !isOpen else { return }
        await withCheckedContinuation { continuation in
            waiting.append(continuation)
            arrivals.forEach { $0.resume() }
            arrivals = []
        }
    }

    func waitUntilReached() async {
        guard waiting.isEmpty else { return }
        await withCheckedContinuation { arrivals.append($0) }
    }

    func open() {
        isOpen = true
        waiting.forEach { $0.resume() }
        waiting = []
    }
}
