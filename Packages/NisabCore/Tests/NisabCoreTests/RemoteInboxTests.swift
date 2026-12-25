#if os(macOS)
import CloudKit
import Foundation
import Synchronization
import Testing
@testable import NisabCore

private final class FakeHandledStorage: HandledRequestStorage {
    private let id = Mutex<String?>(nil)

    func load() -> String? { id.withLock { $0 } }

    func save(_ newID: String) { id.withLock { $0 = newID } }
}

struct RemoteInboxTests {
    private let store = FakeRemoteStore()
    private let handled = FakeHandledStorage()
    private let clock = TestClock(Date(timeIntervalSince1970: 1_793_214_000))

    private func inbox() -> RemoteInbox {
        RemoteInbox(store: store, handled: handled) { [clock] in clock.now }
    }

    private func seed(_ id: String, age: TimeInterval = 0) async {
        await store.seed(CloudRecords.record(RemoteRequest(id: id, sentAt: clock.now.addingTimeInterval(-age))))
    }

    @Test func noRequestTakesNothing() async throws {
        #expect(try await inbox().takeNewRequest() == nil)
        #expect(handled.load() == nil)
    }

    @Test func runsARequestOnceEvenAfterARestart() async throws {
        await seed("r1")
        #expect(try await inbox().takeNewRequest() == "r1")
        #expect(try await inbox().takeNewRequest() == nil)
    }

    @Test(arguments: [(299, "r1"), (301, nil)] as [(TimeInterval, String?)])
    func oldRequestIsDroppedAndNeverRuns(age: TimeInterval, taken: String?) async throws {
        await seed("r1", age: age)
        #expect(try await inbox().takeNewRequest() == taken)
        #expect(handled.load() == "r1")
    }

    @Test func takesARequestWhileAnotherWaits() async throws {
        await seed("r1")
        #expect(try await inbox().takeNewRequest() == "r1")
        await seed("r2")
        #expect(try await inbox().takeNewRequest() == "r2")
    }

    @Test func overlappingChecksNeverRepeatARequest() async throws {
        let inbox = inbox()
        await seed("r1")
        #expect(try await inbox.takeNewRequest() == "r1")
        await store.holdNext(.fetch)
        async let late = inbox.takeNewRequest()
        await store.waitUntilHeld()
        await seed("r2")
        async let next = inbox.takeNewRequest()
        try await Task.sleep(for: .milliseconds(100))
        await store.release()
        #expect(try await [late, next] == [nil, "r2"])
        #expect(try await inbox.takeNewRequest() == nil)
    }

    @Test func failedFetchTakesNothing() async throws {
        await seed("r1")
        await store.failFetches(with: CKError(.networkFailure))
        let inbox = inbox()
        await #expect(throws: CKError.self) { try await inbox.takeNewRequest() }
        #expect(handled.load() == nil)
    }
}

struct RemoteTimingTests {
    private let now = Date(timeIntervalSince1970: 1_793_214_000)

    @Test func nextCheckBacksOff() {
        #expect(RemoteTiming.nextCheck(failures: 0, error: nil) == 30)
        #expect(RemoteTiming.nextCheck(failures: 5, error: CKError(.networkUnavailable)) == 60)
        #expect(RemoteTiming.nextCheck(failures: 5, error: CKError(.networkFailure)) == 60)
        #expect(RemoteTiming.nextCheck(failures: 1, error: CKError(.serviceUnavailable)) == 60)
        #expect(RemoteTiming.nextCheck(failures: 3, error: CKError(.serviceUnavailable)) == 240)
        #expect(RemoteTiming.nextCheck(failures: 5, error: CKError(.serviceUnavailable)) == 300)
    }

    @Test func nextCheckWaitsAsLongAsCloudKitAsks() {
        let limited = CKError(.requestRateLimited, userInfo: [CKErrorRetryAfterKey: 500.0])
        #expect(RemoteTiming.nextCheck(failures: 1, error: limited) == 500)
    }

    @Test func requestedSyncsStartAMinuteApart() {
        #expect(RemoteTiming.startDelay(lastStart: nil, now: now) == 0)
        #expect(RemoteTiming.startDelay(lastStart: now, now: now) == 60)
        #expect(RemoteTiming.startDelay(lastStart: now.addingTimeInterval(-59), now: now) == 1)
        #expect(RemoteTiming.startDelay(lastStart: now.addingTimeInterval(-61), now: now) == 0)
    }

    @Test func clockSetBackDoesNotDelayForLonger() {
        #expect(RemoteTiming.startDelay(lastStart: now.addingTimeInterval(3_600), now: now) == 60)
    }

    @Test func takenSyncIsDroppedAfterTenMinutes() {
        #expect(RemoteTiming.isStillWanted(takenAt: now.addingTimeInterval(-599), now: now))
        #expect(!RemoteTiming.isStillWanted(takenAt: now.addingTimeInterval(-601), now: now))
    }
}
#endif
