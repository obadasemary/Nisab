#if os(macOS)
import CloudKit
import Foundation
import Testing
@testable import NisabCore

struct RemoteCheckerTests {
    private let store = FakeRemoteStore()
    private let handled = FakeHandledStorage()
    private let clock = TestClock(Date(timeIntervalSince1970: 1_793_214_000))

    private func checker() -> RemoteChecker {
        RemoteChecker(
            inbox: RemoteInbox(store: store, handled: handled) { [clock] in clock.now },
            publisher: RemoteMacPublisher(store: store, id: "a", name: "Mac", helperVersion: "0.2") { [clock] in clock.now }
        )
    }

    private func seed(_ id: String, age: TimeInterval = 0) async {
        await store.seed(CloudRecords.record(RemoteRequest(id: id, sentAt: clock.now.addingTimeInterval(-age))))
    }

    private func savedMac() async throws -> RemoteMac {
        try CloudRecords.remoteMac(from: #require(await store.records["remote-mac-a"]))
    }

    @Test func takenRequestIsRecordedAndReportedOnce() async throws {
        let checker = checker()
        let taken = Counter()
        await seed("r1")
        for _ in 1...2 {
            let report = try #require(await checker.check(allowsSync: true) { await taken.add() })
            #expect(report.checkError == nil)
            #expect(report.nextCheck == 30)
        }
        #expect(await taken.count == 1)
        #expect(try await savedMac().lastRequestID == "r1")
    }

    @Test func droppedRequestIsNeverReportedAsTaken() async throws {
        let checker = checker()
        let taken = Counter()
        await seed("r1")
        _ = await checker.check(allowsSync: true) { await taken.add() }
        await seed("r2", age: 301)
        _ = await checker.check(allowsSync: true) { await taken.add() }
        #expect(handled.load() == "r2")
        #expect(await taken.count == 1)
        #expect(try await savedMac().lastRequestID == "r1")
    }

    @Test func requestDroppedByTheSwitchIsNoLongerReported() async throws {
        let checker = checker()
        await seed("r1")
        _ = await checker.check(allowsSync: true) {}
        await checker.forgetRequest()
        _ = await checker.check(allowsSync: true) {}
        #expect(try await savedMac().lastRequestID == nil)
    }

    @Test func switchedOffNeverLooksForRequests() async throws {
        let taken = Counter()
        await seed("r1")
        let report = try #require(await checker().check(allowsSync: false) { await taken.add() })
        #expect(report.nextCheck == 300)
        #expect(await store.fetchCount == 0)
        #expect(await taken.count == 0)
        #expect(await store.records["remote-mac-a"]?["commands"] as? String == "")
    }

    @Test(arguments: [CKError.Code.unknownItem, .invalidArguments, .serverRejectedRequest])
    func undeployedSchemaKeepsCheckingQuietly(code: CKError.Code) async throws {
        await store.failSaves(with: CKError(code))
        await store.failQueries(with: RemoteStoreError.typeMissing)
        let taken = Counter()
        let report = try #require(await checker().check(allowsSync: true) { await taken.add() })
        #expect(report.checkError == nil)
        #expect(report.nextCheck == 30)
        #expect(report.prune == .nothingToDelete)
        #expect(await taken.count == 0)
        guard case .failed = report.publish else {
            Issue.record("The refused save was not reported")
            return
        }
    }

    @Test func failedChecksWaitLongerUntilOneWorks() async throws {
        let checker = checker()
        await store.failFetches(with: CKError(.serviceUnavailable))
        var delays: [TimeInterval] = []
        for _ in 1...4 {
            let report = try #require(await checker.check(allowsSync: true) {})
            #expect(report.checkError != nil)
            delays.append(report.nextCheck)
        }
        await store.failFetches(with: nil)
        delays.append(try #require(await checker.check(allowsSync: true) {}).nextCheck)
        await store.failFetches(with: CKError(.serviceUnavailable))
        delays.append(try #require(await checker.check(allowsSync: true) {}).nextCheck)
        #expect(delays == [60, 120, 240, 300, 30, 60])
    }

    @Test func checkCutShortByTheSwitchWritesNothing() async {
        let checker = checker()
        await store.holdNext(.fetch)
        let check = Task { await checker.check(allowsSync: true) {} }
        await store.waitUntilHeld()
        check.cancel()
        await store.release()
        #expect(await check.value == nil)
        #expect(await store.savedTypes.isEmpty)
    }
}

private actor Counter {
    private(set) var count = 0

    func add() { count += 1 }
}

struct RemoteSyncQueueTests {
    private let now = Date(timeIntervalSince1970: 1_793_214_000)

    @Test func requestsBeforeTheStartShareOneSync() {
        var queue = RemoteSyncQueue()
        let firstAdd = queue.add(at: now)
        #expect(firstAdd)
        let secondAdd = queue.add(at: now.addingTimeInterval(30))
        #expect(!secondAdd)
        let started = queue.start(at: now.addingTimeInterval(40))
        #expect(started)
        let thirdAdd = queue.add(at: now.addingTimeInterval(41))
        #expect(thirdAdd)
    }

    @Test func nextSyncStartsAMinuteAfterTheLast() {
        var queue = RemoteSyncQueue()
        #expect(queue.startDelay(at: now) == 0)
        let firstAdd = queue.add(at: now)
        #expect(firstAdd)
        let started = queue.start(at: now)
        #expect(started)
        #expect(queue.startDelay(at: now.addingTimeInterval(20)) == 40)
    }

    @Test func syncThatCouldNotStartIsDropped() {
        var queue = RemoteSyncQueue()
        let firstAdd = queue.add(at: now)
        #expect(firstAdd)
        let started = queue.start(at: now.addingTimeInterval(601))
        #expect(!started)
        #expect(queue.startDelay(at: now.addingTimeInterval(601)) == 0)
        let secondAdd = queue.add(at: now.addingTimeInterval(602))
        #expect(secondAdd)
    }

    @Test func newerRequestKeepsTheSharedSyncWanted() {
        var queue = RemoteSyncQueue()
        let firstAdd = queue.add(at: now)
        #expect(firstAdd)
        let secondAdd = queue.add(at: now.addingTimeInterval(500))
        #expect(!secondAdd)
        let started = queue.start(at: now.addingTimeInterval(700))
        #expect(started)
    }

    @Test func switchingOffDropsAWaitingSync() {
        var queue = RemoteSyncQueue()
        let firstAdd = queue.add(at: now)
        #expect(firstAdd)
        queue.drop()
        let started = queue.start(at: now.addingTimeInterval(1))
        #expect(!started)
        let secondAdd = queue.add(at: now.addingTimeInterval(2))
        #expect(secondAdd)
    }
}
#endif
