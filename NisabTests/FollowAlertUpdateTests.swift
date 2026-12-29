import CloudKit
import Foundation
import NisabCore
import Testing
import UIKit
@testable import Nisab

@MainActor @Suite(.serialized, .endsAHang)
struct FollowAlertUpdateTests {
    private static let order = ["codex", "claude", "cursor", "gemini", "antigravity"]

    private let rig: FollowRig
    private let delegate = AppDelegate()

    init() throws {
        rig = try FollowRig()
        delegate.settingsDefaults = rig.defaults
        delegate.scheduler = ResetFallbackScheduler(center: FakeFallbackCenter())
        delegate.refreshDeadline = .never
    }

    private func used(_ value: Double, count: Int) -> [String: Double] {
        Dictionary(uniqueKeysWithValues: Self.order.prefix(count).map { ($0, value) })
    }

    private func follow(_ providers: [String], used: [String: Double]) async throws {
        try rig.publish(used)
        let result = await rig.follow.start(FollowChoice(providers)) { [rig] in await rig.repository.newFollowReadings() }
        #expect(result == .started)
        rig.relaunch()
        rig.advance(300)
        DelegateWiring(demoMode: rig.mode(), setupProgress: SetupProgress(defaults: rig.defaults)).connect(delegate)
    }

    private func deliver() async -> UIBackgroundFetchResult? {
        await AppDelegateBackgroundTests.deliver(AppDelegateBackgroundTests.thresholdPayload(), to: delegate)
    }

    private func waitForAnUpdate() async {
        while rig.client.updates.isEmpty { await Task.yield() }
    }

    @Test(arguments: 1...5)
    func alertUpdatesEveryFollowedProviderWithoutAWindow(_ count: Int) async throws {
        try await follow(Array(Self.order.prefix(count)), used: used(30, count: count))
        try rig.publish(used(82, count: count))

        #expect(await deliver() == .newData)

        #expect(rig.client.updates.map(\.used) == [used(82, count: count)])
        #expect(rig.client.updates.last?.providers == Array(Self.order.prefix(count)))
    }

    @Test func alertForAnotherProviderUpdatesTheFollowedOne() async throws {
        try await follow(["codex"], used: ["codex": 30, "claude": 40])
        try rig.publish(["codex": 45, "claude": 82])

        _ = await deliver()

        #expect(rig.client.updates.map(\.used) == [["codex": 45]])
    }

    @Test func activityUpdatesBeforeSlowAlertHistory() async throws {
        try await follow(["claude"], used: ["claude": 30])
        try rig.publish(["claude": 82])
        rig.alertStore.suspendFetches()
        let delivery = Task { await deliver() }

        await waitForAnUpdate()

        #expect(rig.client.updates.map(\.used) == [["claude": 82]])
        rig.alertStore.resumeFetches()
        #expect(await delivery.value == .newData)
    }

    @Test func activityUpdatesBeforeASlowHeartbeat() async throws {
        try await follow(["claude"], used: ["claude": 30])
        try rig.publish(["claude": 82])
        let gate = Gate()
        rig.cloud.holdFetch(recordName: CloudRecords.Heartbeat.recordName, at: gate)
        let delivery = Task { await deliver() }

        await waitForAnUpdate()

        #expect(rig.client.updates.map(\.used) == [["claude": 82]])
        await gate.open()
        #expect(await delivery.value == .newData)
        #expect(rig.client.updates.count == 1)
    }

    @Test(arguments: [["claude": 82.0, "cursor": 91], ["claude": 82.0]])
    func activityUpdatesBeforeASlowAccountLookup(_ used: [String: Double]) async throws {
        rig.setPatience(.zero)
        try await follow(["claude", "cursor"], used: ["claude": 30, "cursor": 90])
        try rig.publish(used)
        let gate = Gate()
        rig.account.holdNextAnswer(at: gate)
        let delivery = Task { await deliver() }

        await waitForAnUpdate()

        #expect(rig.client.updates.map(\.used) == [used])
        await gate.open()
        #expect(await delivery.value == .newData)
    }

    @Test func nothingThatHangsHoldsTheAlertPastTheDeadline() async throws {
        try await follow(["claude"], used: ["claude": 30])
        try rig.publish(["claude": 82])
        let heartbeat = Gate()
        let account = Gate()
        rig.cloud.holdFetch(recordName: CloudRecords.Heartbeat.recordName, at: heartbeat)
        rig.account.holdNextAnswer(at: account)
        rig.alertStore.suspendFetches()
        delegate.refreshDeadline = .milliseconds(50)

        #expect(await deliver() == .newData)

        await waitForAnUpdate()
        #expect(rig.client.updates.map(\.used) == [["claude": 82]])
        await heartbeat.open()
        await account.open()
        rig.alertStore.resumeFetches()
    }

    @Test func failedFetchLeavesTheActivityAlone() async throws {
        try await follow(["claude"], used: ["claude": 30])
        try rig.publish(["claude": 82])
        rig.cloud.failFetches(with: CKError(.networkUnavailable))

        _ = await deliver()

        #expect(rig.client.updates.isEmpty)
        #expect(rig.client.running.map(\.state.used) == [["claude": 30]])
        #expect(rig.client.removed.isEmpty)
    }

    @Test func anAlertAfterTheActivityEndedStartsNothing() async throws {
        try await follow(["claude"], used: ["claude": 30])
        rig.client.dismissAll()
        try rig.publish(["claude": 82])

        _ = await deliver()

        #expect(rig.client.updates.isEmpty)
        #expect(rig.client.started.count == 1)
        #expect(rig.follow.status == .stoppedBySystem)
    }

    @Test func theLogSaysWhatTheAlertDid() async throws {
        try await follow(["claude"], used: ["claude": 30])
        await rig.follow.resume()
        #expect(delegate.follow === rig.follow)

        var before = rig.follow.progress
        try rig.publish(["claude": 82])
        _ = await deliver()
        #expect(rig.follow.alertResult(since: before) == .updated)
        #expect(rig.follow.progress.sentAt == rig.now)

        before = rig.follow.progress
        _ = await deliver()
        #expect(rig.follow.alertResult(since: before) == .unchanged)

        before = rig.follow.progress
        rig.cloud.failFetches(with: CKError(.networkUnavailable))
        _ = await deliver()
        #expect(rig.follow.alertResult(since: before) == .failed)

        await rig.follow.stop()
        #expect(rig.follow.alertResult(since: before) == .noActivity)
    }

    @Test func theLogLineCountsFromTheAlertToTheUpdate() {
        let firedAt = FollowRig.start
        let line = AppDelegate.activityLine(.updated, firedAt: firedAt, sentAt: firedAt + 3, now: firedAt + 20)
        #expect(line == "activity updated, 3 s after the alert")
        #expect(AppDelegate.activityLine(.unchanged, firedAt: firedAt, sentAt: firedAt - 60, now: firedAt + 20) == "activity unchanged, 20 s after the alert")
        #expect(AppDelegate.activityLine(.noActivity, firedAt: firedAt, sentAt: nil, now: firedAt + 20) == "activity none, 20 s after the alert")
        #expect(AppDelegate.activityLine(.failed, firedAt: nil, sentAt: nil, now: firedAt) == "activity failed, unknown time after the alert")
    }

    @Test func withoutTheFeatureNothingIsLogged() throws {
        rig.relaunch(isEnabled: false)
        DelegateWiring(demoMode: rig.mode(), setupProgress: SetupProgress(defaults: rig.defaults)).connect(delegate)
        #expect(delegate.follow == nil)
    }
}
