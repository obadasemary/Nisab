#if os(macOS)
import CloudKit
import Foundation
import Testing
@testable import NisabCore

struct RemoteMacPublisherTests {
    private let store = FakeRemoteStore()
    private let clock = TestClock(Date(timeIntervalSince1970: 1_793_214_000))
    private let publisher: RemoteMacPublisher
    private let day: TimeInterval = 86_400

    init() {
        publisher = RemoteMacPublisher(store: store, id: "a", name: "Mac", helperVersion: "0.2") { [clock] in clock.now }
    }

    private func isFailure(_ outcome: RemoteMacPublisher.Outcome) -> Bool {
        if case .failed = outcome { true } else { false }
    }

    private func seedDevice(_ id: String, daysOld: Double) async {
        let date = clock.now.addingTimeInterval(-daysOld * day)
        await store.seed(CloudRecords.record(RemoteDevice(id: id, name: "iPhone", model: "iPhone", system: "iOS 26.3", appVersion: "1", updatedAt: date)))
    }

    private func seedMac(_ id: String, daysOld: Double) async {
        let date = clock.now.addingTimeInterval(-daysOld * day)
        await store.seed(CloudRecords.record(RemoteMac(id: id, name: "Mac", helperVersion: "0.2", allowsSync: true, lastRequestID: nil, updatedAt: date)))
    }

    @Test func savesOnlyChanges() async throws {
        #expect(await publisher.publishIfNeeded(allowsSync: true, lastRequestID: "r1") == .saved)
        #expect(await publisher.publishIfNeeded(allowsSync: true, lastRequestID: "r1") == .notNeeded)
        #expect(await store.savedTypes == ["RemoteMac"])

        #expect(await publisher.publishIfNeeded(allowsSync: false, lastRequestID: "r1") == .saved)
        let record = try #require(await store.records["remote-mac-a"])
        let expected = RemoteMac(id: "a", name: "Mac", helperVersion: "0.2", allowsSync: false, lastRequestID: "r1", updatedAt: clock.now)
        #expect(try CloudRecords.remoteMac(from: record) == expected)
    }

    @Test func savesAgainAfterADay() async {
        #expect(await publisher.publishIfNeeded(allowsSync: true, lastRequestID: nil) == .saved)
        clock.advance(by: day - 1)
        #expect(await publisher.publishIfNeeded(allowsSync: true, lastRequestID: nil) == .notNeeded)
        clock.advance(by: 1)
        #expect(await publisher.publishIfNeeded(allowsSync: true, lastRequestID: nil) == .saved)
    }

    @Test func failedSwitchWaitsFiveMinutes() async {
        #expect(await publisher.publishIfNeeded(allowsSync: true, lastRequestID: "r1") == .saved)
        await store.failSaves(with: CKError(.networkFailure))
        #expect(isFailure(await publisher.publishIfNeeded(allowsSync: false, lastRequestID: "r1")))
        await store.failSaves(with: nil)
        clock.advance(by: 299)
        #expect(await publisher.publishIfNeeded(allowsSync: false, lastRequestID: "r1") == .notNeeded)
        clock.advance(by: 2)
        #expect(await publisher.publishIfNeeded(allowsSync: false, lastRequestID: "r1") == .saved)
    }

    @Test func changedSwitchDoesNotWaitForAnEarlierFailure() async {
        await store.failSaves(with: CKError(.networkFailure))
        #expect(isFailure(await publisher.publishIfNeeded(allowsSync: true, lastRequestID: nil)))
        await store.failSaves(with: nil)
        #expect(await publisher.publishIfNeeded(allowsSync: false, lastRequestID: nil) == .saved)
    }

    @Test func unsavedRequestIsTriedAtEveryCheck() async {
        #expect(await publisher.publishIfNeeded(allowsSync: true, lastRequestID: "r1") == .saved)
        await store.failSaves(with: CKError(.networkFailure))
        #expect(isFailure(await publisher.publishIfNeeded(allowsSync: true, lastRequestID: "r2")))
        clock.advance(by: 30)
        #expect(isFailure(await publisher.publishIfNeeded(allowsSync: true, lastRequestID: "r2")))
        await store.failSaves(with: nil)
        clock.advance(by: 30)
        #expect(await publisher.publishIfNeeded(allowsSync: true, lastRequestID: "r2") == .saved)
    }

    @Test func switchingBackAfterAFailedSaveIsSaved() async {
        #expect(await publisher.publishIfNeeded(allowsSync: true, lastRequestID: nil) == .saved)
        await store.failSaves(with: CKError(.networkFailure))
        #expect(isFailure(await publisher.publishIfNeeded(allowsSync: false, lastRequestID: nil)))
        await store.failSaves(with: nil)
        #expect(await publisher.publishIfNeeded(allowsSync: true, lastRequestID: nil) == .saved)
    }

    @Test func overlappingSavesKeepTheLastOne() async throws {
        await store.holdNextSave()
        async let first = publisher.publishIfNeeded(allowsSync: true, lastRequestID: nil)
        await store.waitUntilSaveIsHeld()
        async let second = publisher.publishIfNeeded(allowsSync: false, lastRequestID: nil)
        try await Task.sleep(for: .milliseconds(100))
        await store.releaseSave()
        #expect(await [first, second] == [.saved, .saved])
        #expect(await store.records["remote-mac-a"]?["commands"] as? String == "")
    }

    @Test func unsavedRequestWaitsAsLongAsCloudKitAsks() async {
        await store.failSaves(with: CKError(.requestRateLimited, userInfo: [CKErrorRetryAfterKey: 500.0]))
        #expect(isFailure(await publisher.publishIfNeeded(allowsSync: true, lastRequestID: "r1")))
        await store.failSaves(with: nil)
        clock.advance(by: 499)
        #expect(await publisher.publishIfNeeded(allowsSync: true, lastRequestID: "r1") == .notNeeded)
        clock.advance(by: 1)
        #expect(await publisher.publishIfNeeded(allowsSync: true, lastRequestID: "r1") == .saved)
    }

    @Test func clockSetBackDoesNotStallARetry() async {
        await store.failSaves(with: CKError(.networkFailure))
        #expect(isFailure(await publisher.publishIfNeeded(allowsSync: false, lastRequestID: nil)))
        await store.failSaves(with: nil)
        clock.advance(by: -3_600)
        #expect(await publisher.publishIfNeeded(allowsSync: false, lastRequestID: nil) == .saved)
    }

    @Test func pruneDeletesOnlyOldRecordsOnceADay() async {
        await seedMac("new", daysOld: 89)
        await seedMac("old", daysOld: 91)
        await seedDevice("new", daysOld: 89)
        await seedDevice("old", daysOld: 91)
        #expect(await publisher.pruneIfDue() == .deleted(2))
        #expect(await Set(store.records.keys) == ["remote-mac-new", "remote-device-new"])

        await seedDevice("old", daysOld: 91)
        clock.advance(by: day - 1)
        #expect(await publisher.pruneIfDue() == nil)
        clock.advance(by: 1)
        #expect(await publisher.pruneIfDue() == .deleted(1))
    }

    @Test func pruneKeepsThisMac() async {
        await seedMac("a", daysOld: 91)
        #expect(await publisher.pruneIfDue() == .nothingToDelete)
        #expect(await store.records["remote-mac-a"] != nil)
    }

    @Test func pruneBeforeTheDeployDeletesNothing() async {
        await store.failQueries(with: RemoteStoreError.typeMissing)
        #expect(await publisher.pruneIfDue() == .nothingToDelete)
    }

    @Test func failureTextHidesTheMacID() async {
        await store.failSaves(with: FakeStoreError(description: "Refused remote-mac-4C1D-22 and remote-device-9F for user@example.com"))
        let outcome = await publisher.publishIfNeeded(allowsSync: true, lastRequestID: nil)
        #expect(outcome == .failed("Refused <redacted> and <redacted> for <redacted>"))
    }
}
#endif
