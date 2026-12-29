import CloudKit
import Foundation
import NisabCore
import SwiftData
import Testing
@testable import Nisab

@MainActor @Suite(.endsAHang)
struct FollowEndTests {
    private let rig: FollowRig

    init() async throws {
        rig = try FollowRig()
        try rig.publish(["claude": 20, "cursor": 90])
        #expect(await rig.start("claude", "cursor") == .started)
        rig.advance(300)
    }

    private func expectRemoved() {
        #expect(rig.client.running.isEmpty)
        #expect(rig.client.updates.isEmpty)
        #expect(rig.follow.status == .off)
        #expect(rig.defaults.object(forKey: FollowStorage.choiceKey) == nil)
    }

    @Test func signingOutRemovesTheActivity() async {
        rig.cloud.failFetches(with: CKError(.notAuthenticated))
        await rig.repository.refresh()
        expectRemoved()
    }

    @Test func missingRecordRemovesTheActivity() async throws {
        try await rig.cloud.delete(recordNames: [CloudRecords.Snapshot.recordName])
        await rig.repository.refresh()
        expectRemoved()
    }

    @Test func missingRecordCannotStartFromTheSavedSnapshot() async throws {
        try await rig.cloud.delete(recordNames: [CloudRecords.Snapshot.recordName])
        await rig.repository.refresh()
        #expect(rig.repository.snapshot != nil)

        #expect(await rig.start("claude") == .noReading)
        #expect(rig.client.started.count == 1)
    }

    @Test func unreadableRecordKeepsTheActivity() async throws {
        let record = CloudRecords.record(try FollowRig.snapshot(["claude": 82], at: rig.now, resetsAt: rig.now + 60))
        record["schemaVersion"] = CloudRecords.schemaVersion + 1
        rig.cloud.seed(record)

        await rig.repository.refresh()

        #expect(rig.client.running.count == 1)
        #expect(rig.client.updates.isEmpty)
        #expect(rig.follow.status == .following)
        #expect(await rig.start("cursor", "claude") == .started)
        #expect(rig.client.updates.map(\.used) == [["claude": 20, "cursor": 90]])
    }

    @Test(arguments: [CKError.Code.networkUnavailable, .operationCancelled, .serviceUnavailable])
    func failedFetchKeepsTheActivity(_ code: CKError.Code) async {
        rig.cloud.failFetches(with: CKError(code))
        await rig.repository.refresh()
        #expect(rig.client.running.count == 1)
        #expect(rig.follow.status == .following)
    }

    @Test func anotherAccountRemovesTheActivity() async {
        rig.account.signIn("B")
        await rig.follow.checkAccount()
        expectRemoved()
    }

    @Test func anotherAccountIsNoticedAtLaunch() async {
        rig.account.signIn("B")
        rig.relaunch()
        await rig.follow.resume()
        expectRemoved()
    }

    @Test func failedAccountLookupKeepsIt() async {
        rig.account.signIn(nil)
        await rig.follow.checkAccount()
        #expect(rig.client.running.count == 1)
        #expect(rig.follow.status == .following)
        rig.account.signIn("A")
        await rig.follow.checkAccount()
        #expect(rig.client.running.count == 1)
    }

    @Test func onlyAHashOfTheAccountIsSaved() async throws {
        rig.account.signIn("_private-account-name")
        #expect(await rig.start("claude") == .started)
        let saved = rig.defaults.dictionaryRepresentation().filter { $0.key.hasPrefix("follow.") }
        #expect(saved.count == 3)
        #expect(!String(describing: saved).contains("private-account-name"))
        #expect(!saved.values.compactMap { $0 as? Data }.contains { String(bytes: $0, encoding: .utf8)?.contains("private-account-name") == true })
    }

    @Test func anotherAccountNeverShowsTheOldReadings() async throws {
        let before = rig.client.published.count
        rig.account.signIn("B")
        try rig.publish(["claude": 5], failed: ["cursor"], at: rig.now - 3_600)
        rig.relaunch()
        async let resumed: Void = rig.follow.resume()
        async let refreshed = rig.repository.refresh()
        _ = await (resumed, refreshed)
        #expect(rig.client.running.isEmpty)
        #expect(rig.client.published.count == before)

        #expect(await rig.start("cursor", "claude") == .started)
        #expect(rig.client.started.last?.state.used == ["claude": 5])

        rig.relaunch()
        await rig.follow.resume()
        await rig.repository.refresh()
        #expect(rig.client.published.dropFirst(before).allSatisfy { $0.used == ["claude": 5] })
        #expect(rig.repository.lastHealthyReadings.keys.sorted() == ["claude"])
    }

    @Test func aRefreshBeforeTheAccountIsKnownHoldsBackKeptRows() async throws {
        rig.account.signIn("B")
        try rig.publish(["claude": 25])
        let gate = Gate()
        rig.account.holdNextAnswer(at: gate)
        let refresh = Task { await rig.repository.refresh() }
        await gate.waitUntilReached()

        #expect(rig.client.updates.isEmpty)

        await gate.open()
        await refresh.value
        expectRemoved()
    }

    @Test func aCompleteReadingDoesNotWaitForTheAccount() async throws {
        try rig.publish(["claude": 25, "cursor": 95])
        let gate = Gate()
        rig.account.holdNextAnswer(at: gate)
        let refresh = Task { await rig.repository.refresh() }
        await gate.waitUntilReached()

        #expect(rig.client.updates.map(\.used) == [["claude": 25, "cursor": 95]])

        await gate.open()
        await refresh.value
        #expect(rig.client.running.count == 1)
    }

    @Test func aFailedLookupHoldsBackKeptRows() async throws {
        rig.account.signIn(nil)
        try rig.publish(["claude": 25])

        await rig.repository.refresh()

        #expect(rig.client.updates.isEmpty)
        #expect(rig.client.running.count == 1)
    }

    @Test func aSlowLookupDoesNotRemoveANewerActivity() async throws {
        rig.account.signIn("B")
        let gate = Gate()
        rig.account.holdNextAnswer(at: gate)
        let slow = Task { await rig.follow.checkAccount() }
        await gate.waitUntilReached()
        rig.account.signIn("A")
        await rig.follow.checkAccount()
        await gate.open()
        await slow.value
        #expect(rig.client.running.count == 1)
    }

    @Test func startInAnotherAccountRemovesTheOldActivityFirst() async throws {
        rig.account.signIn("B")
        try rig.publish(["claude": 5])

        #expect(await rig.start("claude", "cursor") == .started)

        #expect(rig.client.removed == ["new-1"])
        #expect(rig.client.updates.isEmpty)
        #expect(rig.client.started.last?.state.used == ["claude": 5])
    }

    @Test func startAfterAFailedLookupNeverMixesTwoAccounts() async throws {
        try rig.publish(["claude": 5])
        rig.account.signIn(nil)
        let gate = Gate()
        rig.account.holdNextAnswer(at: gate)
        let start = Task { await rig.start("claude", "cursor") }
        await gate.waitUntilReached()
        rig.account.signIn("B")
        await gate.open()

        _ = await start.value

        #expect(rig.client.updates.isEmpty)
        #expect(rig.client.started.count == 1)
    }

    @Test func startWithoutReadingsNeverKeepsAnotherAccountsRows() async {
        rig.account.signIn(nil)
        let gate = Gate()
        rig.account.holdNextAnswer(at: gate)
        let start = Task { await rig.follow.start(FollowChoice(["claude", "cursor"])) { nil } }
        await gate.waitUntilReached()
        rig.account.signIn("B")
        await gate.open()

        #expect(await start.value == .noReading)

        expectRemoved()
        #expect(rig.client.started.count == 1)
    }

    @Test func stopDuringTheFirstAccountCheckCancelsTheUpdate() async {
        let gate = Gate()
        rig.account.holdNextAnswer(at: gate)
        let start = Task { await rig.start("claude") }
        await gate.waitUntilReached()

        await rig.follow.stop()
        await gate.open()

        #expect(await start.value == .cancelled)
        expectRemoved()
        #expect(rig.client.started.count == 1)
    }

    @Test(arguments: [false, true])
    func stopWhileLookingForTheActivitySavesNothing(_ forgets: Bool) async throws {
        let readings = try FollowRig.snapshot(["claude": 25], at: rig.now, resetsAt: rig.now + 7_200).followReadings
        let gate = Gate()
        rig.client.holdNextLookup(at: gate)
        let start = Task { await rig.follow.start(FollowChoice(["claude"])) { readings } }
        await gate.waitUntilReached()

        let stop = Task { await forgets ? rig.follow.forget() : rig.follow.stop() }
        while rig.follow.status != .off { await Task.yield() }
        await gate.open()

        #expect(await start.value == .cancelled)
        await stop.value
        expectRemoved()
        #expect(rig.client.started.count == 1)
        rig.relaunch()
        #expect(rig.follow.choice.providers == (forgets ? [] : ["claude", "cursor"]))
    }

    @Test func anAccountThatChangesDuringStartShowsNothing() async throws {
        await rig.follow.stop()
        let before = rig.cloud.fetchCount
        rig.cloud.holdFetches()
        let start = Task { await rig.start("claude", "cursor") }
        while rig.cloud.fetchCount < before + 2 { await Task.yield() }
        rig.account.signIn("B")
        rig.cloud.releaseFetches()

        #expect(await start.value == .noReading)

        #expect(rig.client.started.count == 1)
        #expect(rig.client.running.isEmpty)
        #expect(rig.follow.status == .off)
    }

    @Test func readingNewerThanTheSnapshotIsIgnored() async throws {
        await rig.follow.stop()
        try rig.publish(["claude": 5], failed: ["cursor"], at: rig.now - 3_600)
        await rig.repository.refresh()
        #expect(rig.repository.lastHealthyReadings["claude"]?.usage.primary?.usedPercent == 20)

        #expect(await rig.start("claude", "cursor") == .started)

        #expect(rig.client.started.last?.state.used == ["claude": 5])
    }

    @Test func deletingICloudDataRemovesTheActivity() async throws {
        let deletion = try DeletionRig()
        let follow = rig.follow
        deletion.app.deletion.stopFollowing = { await follow.forget() }

        await deletion.app.deletion.confirmAndRun()

        #expect(deletion.app.deletion.state == .deleted)
        expectRemoved()
        #expect(rig.follow.choice.providers.isEmpty)
    }

    @Test func liveSessionStopsFollowingWhenItsDataIsDeleted() async throws {
        let configuration = ModelConfiguration(schema: NisabApp.schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: NisabApp.schema, configurations: configuration)
        let live = AppSession.live(container: container, defaults: rig.defaults)
        #expect(live.deletion?.stopFollowing != nil)
        #expect(live.repository.onFetched != nil)
        #expect(live.follow.isEnabled == FollowFeature.isEnabled)
    }
}
