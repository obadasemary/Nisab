import CloudKit
import Foundation
import NisabCore
import SwiftData
import Synchronization
import Testing
@testable import Nisab

private let t0 = Date(timeIntervalSince1970: 1_798_000_000)

@MainActor
struct RemoteRepositoryTests {
    private static let notSent = RemoteRepository.Status.notSent(String(localized: "Couldn’t send the request. Check your internet connection."))

    @Test func tapReadsICloudFirst() async throws {
        let rig = try await Rig(shown: t0 - 3_600, inICloud: t0 - 60)
        await rig.remote.syncNow()
        await rig.followOnce()
        #expect(rig.remote.status == .asking)
        #expect(rig.snapshots.snapshot?.generatedAt == t0 - 60)
    }

    @Test func undeployedSchemaHidesEverything() async throws {
        let rig = try await Rig()
        await rig.remote.refresh()
        #expect(rig.remote.availability == .on)

        await rig.store.failQueries(with: RemoteStoreError.typeMissing)
        await rig.remote.refresh()
        #expect(rig.remote.availability == .unknown)
        #expect(rig.defaults.string(forKey: RemoteRepository.availabilityKey) == "unknown")

        await rig.remote.syncNow()
        #expect(rig.remote.status == .idle)
        #expect(rig.snapshots.state == .loaded)
        #expect(await rig.store.saved.isEmpty)
    }

    @Test func oldHelperAsksForAnUpdateAndSendsNothing() async throws {
        let rig = try await Rig(allowsSync: nil)
        await rig.snapshots.refresh()
        await rig.remote.refresh()
        #expect(rig.remote.availability == .needsUpdate)

        await rig.remote.syncNow()
        #expect(rig.remote.status == .idle)
        #expect(await rig.store.saved.isEmpty)
    }

    @Test func sendsOneRequestPerTap() async throws {
        let rig = try await Rig()
        async let first: Void = rig.remote.syncNow()
        async let second: Void = rig.remote.syncNow()
        _ = await (first, second)
        await rig.remote.syncNow()
        #expect(rig.remote.isWaiting)
        #expect(await rig.store.saved.map(\.recordType) == [CloudRecords.RemoteRequest.type])
    }

    @Test func doesNotSendWhenTheMacTurnedItOff() async throws {
        let rig = try await Rig(allowsSync: false)
        rig.defaults.set("on", forKey: RemoteRepository.availabilityKey)
        let remote = rig.makeRemote()
        #expect(remote.availability == .on)

        await remote.syncNow()

        #expect(remote.availability == .off)
        #expect(remote.status == .idle)
        #expect(!remote.isWaiting)
        #expect(await rig.store.saved.isEmpty)
    }

    @Test func failedSaveIsNotSent() async throws {
        let rig = try await Rig()
        await rig.store.failSaves(with: CKError(.networkFailure))
        await rig.remote.syncNow()
        #expect(rig.remote.status == Self.notSent)
        #expect(!rig.remote.isWaiting)

        await rig.store.failSaves(with: nil)
        await rig.remote.syncNow()
        #expect(rig.remote.status == .asking)
    }

    @Test func signedOutWhileSendingSaysSo() async throws {
        let rig = try await Rig()
        await rig.store.failSaves(with: CKError(.notAuthenticated))
        await rig.remote.syncNow()
        #expect(rig.remote.status == .notSent(SnapshotRepository.notAuthenticatedMessage))
    }

    @Test func clearingTheCacheDuringATapStillSends() async throws {
        let rig = try await Rig()
        rig.cloud.holdFetches()
        let tap = Task { await rig.remote.syncNow() }
        while rig.cloud.fetchCount < 2 { await Task.yield() }
        let clear = Task { await rig.snapshots.clearCache() }
        while rig.cloud.fetchCount < 4 { await Task.yield() }
        rig.cloud.releaseFetches()
        await tap.value
        await clear.value
        #expect(rig.remote.status == .asking)
        #expect(await rig.store.saved.count == 1)
    }

    @Test func stalledConnectionEndsTheTap() async throws {
        let rig = try await Rig()
        await rig.store.stall()
        let remote = rig.makeRemote(answerLimit: .milliseconds(50))
        await remote.syncNow()
        #expect(remote.status == Self.notSent)
        #expect(await rig.store.endedStalls == 0)
    }

    @Test func offlineTapIsNotSent() async throws {
        let rig = try await Rig()
        rig.cloud.failFetches(with: CKError(.networkUnavailable))
        await rig.remote.syncNow()
        #expect(rig.remote.status == Self.notSent)
        #expect(await rig.store.saved.isEmpty)
    }

    @Test func signedOutTapLeavesItToTheBanner() async throws {
        let rig = try await Rig()
        rig.cloud.failFetches(with: CKError(.notAuthenticated))
        await rig.remote.syncNow()
        #expect(rig.remote.status == .idle)
        #expect(rig.snapshots.state == .error(SnapshotRepository.notAuthenticatedMessage))
    }

    @Test func finishesWhenNewNumbersArrive() async throws {
        let rig = try await Rig()
        await rig.remote.syncNow()
        await rig.followOnce()
        #expect(rig.remote.status == .asking)

        let request = try #require(await rig.store.saved.first?["requestID"] as? String)
        await rig.seedMac(lastRequestID: request)
        await rig.followOnce()
        #expect(rig.remote.status == .syncing(macName: "Studio"))

        try rig.seedReading(at: t0 + 30)
        await rig.followOnce()
        #expect(rig.remote.status == .idle)
        #expect(!rig.remote.isWaiting)
        #expect(rig.snapshots.snapshot?.generatedAt == t0 + 30)
    }

    @Test func readsEveryFiveSecondsAndGivesUpAfterTwoMinutes() async throws {
        let rig = try await Rig()
        await rig.remote.syncNow()
        rig.sleeper.allow(100)
        await rig.remote.follow()
        #expect(rig.remote.status == .noAnswer)
        #expect(!rig.remote.isWaiting)
        #expect(rig.sleeper.slept == Array(repeating: .seconds(5), count: 24))
    }

    @Test func followsAnotherPhonesRequest() async throws {
        let rig = try await Rig()
        await rig.remote.syncNow()
        rig.sleeper.advance(110)
        await rig.store.seed(CloudRecords.record(RemoteRequest(id: "other", sentAt: t0 + 100)))
        await rig.followOnce()
        rig.sleeper.advance(60)
        await rig.followOnce()
        #expect(rig.remote.status == .asking)

        await rig.seedMac(lastRequestID: "other")
        await rig.followOnce()
        #expect(rig.remote.status == .syncing(macName: "Studio"))

        rig.sleeper.advance(360)
        await rig.followOnce()
        #expect(rig.remote.status == .slow)
    }

    @Test func aFailedSyncLeavesItToTheBanner() async throws {
        let rig = try await Rig()
        await rig.remote.syncNow()
        rig.cloud.seed(CloudRecords.record(Heartbeat(lastSeenAt: t0 + 30, macName: "Studio", helperVersion: "0.1.13", lastError: "Timed out")))
        await rig.followOnce()
        #expect(rig.remote.status == .idle)
        #expect(!rig.remote.isWaiting)
    }

    @Test func carriesOnAfterTheBackground() async throws {
        let rig = try await Rig()
        await rig.remote.syncNow()
        await rig.followOnce()
        #expect(rig.remote.isWaiting)

        rig.sleeper.advance(130)
        await rig.followOnce()
        #expect(rig.remote.status == .noAnswer)
    }

    @Test func cancelledFollowKeepsTheWait() async throws {
        let rig = try await Rig()
        await rig.remote.syncNow()
        rig.sleeper.advance(130)
        rig.cloud.holdFetches()
        let fetches = rig.cloud.fetchCount
        let lastFetchAt = rig.snapshots.lastFetchAt
        let follow = Task { await rig.remote.follow() }
        while rig.cloud.fetchCount == fetches { await Task.yield() }
        follow.cancel()
        rig.cloud.releaseFetches()
        await follow.value
        while rig.snapshots.lastFetchAt == lastFetchAt { await Task.yield() }
        #expect(rig.remote.isWaiting)
        #expect(rig.remote.status == .asking)
    }

    @Test func offlineWaitEndsWithoutBlamingTheMac() async throws {
        let rig = try await Rig()
        await rig.remote.syncNow()
        rig.cloud.failFetches(with: CKError(.networkUnavailable))
        rig.sleeper.allow(100)
        await rig.remote.follow()
        #expect(rig.remote.status == .idle)
        #expect(!rig.remote.isWaiting)
    }

    @Test func unreadableMacsEndInAMessage() async throws {
        let rig = try await Rig()
        await rig.remote.syncNow()
        await rig.store.failQueries(with: CKError(.serverRejectedRequest))
        rig.sleeper.allow(100)
        await rig.remote.follow()
        #expect(rig.remote.status == .noAnswer)
        #expect(!rig.remote.isWaiting)
        #expect(rig.sleeper.slept.count == 24)
    }

    @Test func unreadableMacsDoNotHideNewNumbers() async throws {
        let rig = try await Rig()
        await rig.remote.syncNow()
        try #require(rig.remote.isWaiting)
        await rig.store.failQueries(with: CKError(.serverRejectedRequest))
        try rig.seedReading(at: t0 + 30)
        await rig.followOnce()
        #expect(rig.remote.status == .idle)
        #expect(!rig.remote.isWaiting)
        #expect(rig.snapshots.snapshot?.generatedAt == t0 + 30)
    }

    @Test func turningItOffEndsTheWait() async throws {
        let rig = try await Rig()
        await rig.remote.syncNow()
        await rig.seedMac(allowsSync: false)
        await rig.followOnce()
        #expect(rig.remote.status == .idle)
        #expect(rig.remote.availability == .off)
    }

    @Test func newNumbersClearAnOldMessage() async throws {
        let rig = try await Rig()
        await rig.remote.syncNow()
        rig.sleeper.advance(130)
        await rig.followOnce()
        await rig.snapshots.refresh()
        await rig.remote.refresh()
        #expect(rig.remote.status == .noAnswer)

        try rig.seedReading(at: t0 + 300)
        await rig.snapshots.refresh()
        await rig.remote.refresh()
        #expect(rig.remote.status == .idle)
    }

    @Test func sampleDataNeverWrites() async throws {
        let sample = try AppSession.demo(now: t0)
        await sample.remote.refresh()
        await sample.remote.syncNow()
        await sample.remote.follow()
        #expect(sample.remote.availability == .unknown)
        #expect(sample.remote.status == .idle)
        #expect(!sample.remote.isWaiting)
    }

    @Test func offlineKeepsTheLastAvailability() async throws {
        let rig = try await Rig()
        await rig.snapshots.refresh()
        await rig.remote.refresh()
        await rig.store.failQueries(with: CKError(.networkUnavailable))
        await rig.remote.refresh()
        #expect(rig.remote.availability == .on)
        #expect(rig.makeRemote().availability == .on)
    }
}

@MainActor
private struct Rig {
    let store = FakeRemoteStore()
    let cloud = FakeCloudStore()
    let sleeper = TestSleeper(t0)
    let defaults: UserDefaults
    let snapshots: SnapshotRepository
    let remote: RemoteRepository
    private let container: ModelContainer

    init(shown: Date = t0 - 60, inICloud: Date = t0 - 60, allowsSync: Bool? = true) async throws {
        defaults = try #require(UserDefaults(suiteName: "RemoteRepositoryTests-\(UUID())"))
        let configuration = ModelConfiguration(schema: NisabApp.schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        container = try ModelContainer(for: NisabApp.schema, configurations: configuration)
        container.mainContext.insert(CachedSnapshot(try Self.snapshot(at: shown)))
        container.mainContext.insert(CachedHeartbeat(Self.heartbeat(at: shown)))
        try container.mainContext.save()
        snapshots = SnapshotRepository(store: cloud, context: container.mainContext)
        remote = RemoteRepository(store: store, snapshots: snapshots, defaults: defaults, answerLimit: .never, now: sleeper.now, sleep: sleeper.sleep)
        try seedReading(at: inICloud)
        if let allowsSync { await seedMac(allowsSync: allowsSync) }
    }

    func makeRemote(answerLimit: Duration = .never) -> RemoteRepository {
        RemoteRepository(store: store, snapshots: snapshots, defaults: defaults, answerLimit: answerLimit, now: sleeper.now, sleep: sleeper.sleep)
    }

    func followOnce() async {
        await remote.follow()
    }

    func seedReading(at date: Date) throws {
        cloud.seed(CloudRecords.record(try Self.snapshot(at: date)))
        cloud.seed(CloudRecords.record(Self.heartbeat(at: date)))
    }

    func seedMac(allowsSync: Bool = true, lastRequestID: String? = nil) async {
        await store.seed(CloudRecords.record(RemoteMac(
            id: "1", name: "Studio", helperVersion: "0.1.13", allowsSync: allowsSync, lastRequestID: lastRequestID, updatedAt: t0 - 60
        )))
    }

    private static func snapshot(at date: Date) throws -> UsageSnapshot {
        try UsageSnapshot(generatedAt: date, cliVersion: "0.14.0", macName: "Studio", usageJSON: Data("[]".utf8))
    }

    private static func heartbeat(at date: Date) -> Heartbeat {
        Heartbeat(lastSeenAt: date, macName: "Studio", helperVersion: "0.1.13", lastError: nil)
    }
}

private final class TestSleeper: Sendable {
    private struct State {
        var date: Date
        var allowed = 0
        var slept: [Duration] = []
    }

    private let state: Mutex<State>

    init(_ date: Date) {
        state = Mutex(State(date: date))
    }

    var slept: [Duration] { state.withLock { $0.slept } }

    func allow(_ count: Int) {
        state.withLock { $0.allowed = count }
    }

    func advance(_ seconds: TimeInterval) {
        state.withLock { $0.date += seconds }
    }

    @Sendable func now() -> Date {
        state.withLock { $0.date }
    }

    @Sendable func sleep(_ duration: Duration) async throws {
        try state.withLock { state in
            guard state.allowed > 0 else { throw CancellationError() }
            state.allowed -= 1
            state.slept.append(duration)
            state.date += TimeInterval(duration.components.seconds)
        }
    }
}
