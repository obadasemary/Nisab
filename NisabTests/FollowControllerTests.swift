import CloudKit
import Foundation
import NisabCore
import SwiftData
import Testing
@testable import Nisab

@MainActor @Suite(.endsAHang)
struct FollowControllerTests {
    private let rig: FollowRig

    init() throws {
        rig = try FollowRig()
    }

    private func follow(_ used: [String: Double], failed: [String] = []) async throws {
        try rig.publish(used, failed: failed)
        let result = await rig.follow.start(FollowChoice(used.keys.sorted() + failed)) { [rig] in await rig.repository.newFollowReadings() }
        #expect(result == .started)
    }

    @Test(arguments: 1...5)
    func startShowsTheChosenProvidersInOrder(_ count: Int) async throws {
        let providers = Array(["codex", "antigravity", "claude", "gemini", "cursor"].prefix(count))
        try rig.publish(["antigravity": 10, "claude": 20, "codex": 30, "cursor": 40, "gemini": 50])

        let result = await rig.follow.start(FollowChoice(providers)) { [rig] in await rig.repository.newFollowReadings() }

        #expect(result == .started)
        #expect(rig.client.started.map(\.state.providers) == [providers])
        #expect(rig.client.started.first?.startedAt == rig.now)
        #expect(rig.client.started.first?.isSample == false)
        #expect(rig.follow.status == .following)
        #expect(rig.follow.choice == FollowChoice(providers))
    }

    @Test func startThenChangeKeepsOneActivity() async throws {
        try await follow(["claude": 20, "codex": 30])

        #expect(await rig.start("codex", "claude") == .started)

        #expect(rig.client.started.count == 1)
        #expect(rig.client.updates.count == 1)
        #expect(rig.client.updates.last?.providers == ["codex", "claude"])
        #expect(rig.follow.choice.providers == ["codex", "claude"])
    }

    @Test func newReadingUpdatesTheActivity() async throws {
        try await follow(["claude": 20])
        rig.advance(300)
        try rig.publish(["claude": 82])

        await rig.repository.refresh()

        #expect(rig.client.updates.last?.used == ["claude": 82])
        #expect(rig.client.updates.last?.preparedAt == rig.now)
    }

    @Test func olderFetchFinishingLastChangesNothing() async throws {
        try await follow(["claude": 20])
        rig.advance(600)
        let older = try FollowRig.snapshot(["claude": 40], at: rig.now - 300, resetsAt: rig.now + 7_200).followReadings
        let newer = try FollowRig.snapshot(["claude": 82], at: rig.now, resetsAt: rig.now + 7_200).followReadings
        let gate = Gate()
        rig.client.holdNextUpdate(at: gate)
        let first = Task { await rig.follow.update(newer) }
        await gate.waitUntilReached()
        let last = Task { await rig.follow.update(older) }
        await Task.yield()
        await gate.open()
        await first.value
        await last.value

        #expect(rig.client.updates.map(\.used) == [["claude": 82]])
    }

    @Test func overlappingRefreshesKeepTheNewerReading() async throws {
        try await follow(["claude": 20])
        rig.advance(300)
        let fetched = rig.cloud.fetchCount
        rig.cloud.holdFetches()
        let first = Task { await rig.repository.refresh() }
        while rig.cloud.fetchCount < fetched + 2 { await Task.yield() }
        let second = Task { await rig.repository.refresh() }
        while rig.cloud.fetchCount < fetched + 4 { await Task.yield() }
        try rig.publish(["claude": 82])
        rig.cloud.releaseFetches()
        _ = await (first.value, second.value)

        #expect(rig.client.updates.map(\.used) == [["claude": 82]])
    }

    @Test func sameLookIsNotSentAgain() async throws {
        try await follow(["claude": 20])
        rig.advance(60)

        await rig.repository.refresh()
        await rig.follow.resume()

        #expect(rig.client.updates.isEmpty)
    }

    @Test func openingAfterTheResetShowsShouldBeBack() async throws {
        try await follow(["claude": 100, "cursor": 20])
        rig.advance(7_260)
        rig.cloud.failFetches(with: CKError(.networkUnavailable))
        rig.relaunch()

        await rig.follow.resume()

        let state = try #require(rig.client.updates.last)
        #expect(state.rows.map { state.phase(of: $0, isStale: false) } == [.shouldBeBack, .resetPassed])
    }

    @Test func aResetTheSystemAlreadyShowedIsNotSentAgain() async throws {
        try await follow(["claude": 100])
        let state = try #require(rig.client.started.last?.state)
        #expect(state.phase(of: state.rows[0], isStale: true) == .shouldBeBack)
        rig.advance(7_260)
        rig.cloud.failFetches(with: CKError(.networkUnavailable))
        rig.relaunch()

        await rig.follow.resume()

        #expect(rig.client.updates.isEmpty)
    }

    @Test func missingProviderStaysAndStartStillWorks() async throws {
        try await follow(["claude": 20, "cursor": 30])
        rig.advance(300)
        try rig.publish(["claude": 25])
        await rig.repository.refresh()
        #expect(rig.client.updates.last?.used == ["claude": 25, "cursor": 30])

        await rig.follow.stop()
        #expect(await rig.start("cursor", "claude") == .started)

        #expect(rig.client.started.last?.state.used == ["claude": 25])
        #expect(rig.follow.choice.providers == ["cursor", "claude"])
        rig.advance(300)
        try rig.publish(["claude": 26, "cursor": 31])
        await rig.repository.refresh()
        #expect(rig.client.updates.last?.providers == ["cursor", "claude"])
    }

    @Test func providerWithAnErrorKeepsItsLastRow() async throws {
        try await follow(["claude": 20, "cursor": 30])
        rig.advance(300)
        try rig.publish(["claude": 25], failed: ["cursor"])

        await rig.repository.refresh()

        #expect(rig.client.updates.last?.used == ["claude": 25, "cursor": 30])
    }

    @Test func startNeedsAReading() async throws {
        #expect(await rig.start("claude") == .noReading)
        try rig.publish(["codex": 20])
        #expect(await rig.start("claude") == .noReading)
        rig.cloud.failFetches(with: CKError(.networkUnavailable))
        #expect(await rig.start("codex") == .noReading)

        #expect(rig.client.started.isEmpty)
        #expect(rig.follow.status == .off)
    }

    @Test func startNeedsAnAccount() async throws {
        try rig.publish(["claude": 20])
        rig.account.signIn(nil)

        #expect(await rig.start("claude") == .noReading)

        #expect(rig.client.started.isEmpty)
    }

    @Test func refusedStartIsNotFollowing() async throws {
        try rig.publish(["claude": 20])
        rig.client.refuse(true)

        #expect(await rig.start("claude") == .failed)

        #expect(rig.follow.status == .off)
        rig.relaunch()
        await rig.follow.resume()
        #expect(rig.follow.status == .off)
    }

    @Test func liveActivitiesOffStartsNothing() async throws {
        try rig.publish(["claude": 20])
        rig.client.allow(false)

        #expect(await rig.start("claude") == .notAllowed)
        #expect(rig.follow.status == .notAllowed)
        #expect(rig.client.started.isEmpty)

        rig.client.allow(true)
        await rig.follow.resume()
        #expect(rig.follow.status == .off)
    }

    @Test func launchContinuesTheActivity() async throws {
        try await follow(["claude": 20])
        rig.relaunch()
        #expect(rig.follow.choice.providers == ["claude"])

        await rig.follow.resume()
        #expect(rig.follow.status == .following)
        rig.advance(300)
        try rig.publish(["claude": 82])
        await rig.repository.refresh()

        #expect(rig.client.started.count == 1)
        #expect(rig.client.updates.last?.used == ["claude": 82])
    }

    @Test func launchRemovesAnEndedActivity() async throws {
        try await follow(["claude": 20])
        rig.client.endAll()
        rig.relaunch()

        await rig.follow.resume()

        #expect(rig.client.removed == ["new-1"])
    }

    @Test(arguments: [true, false])
    func eightHoursLaterTheAppSaysStopped(_ isStillListed: Bool) async throws {
        try await follow(["claude": 20])
        if isStillListed { rig.client.endAll() } else { rig.client.dismissAll() }
        rig.relaunch()

        await rig.follow.resume()
        #expect(rig.follow.status == .stoppedBySystem)

        #expect(await rig.start("claude") == .started)
        #expect(rig.follow.status == .following)
        #expect(rig.client.started.count == 2)
    }

    @Test func seenMessageAboutTheEndDoesNotComeBack() async throws {
        try await follow(["claude": 20])
        rig.client.endAll()
        await rig.follow.resume()

        rig.follow.dismissStopped()

        #expect(rig.follow.status == .off)
        rig.relaunch()
        await rig.follow.resume()
        #expect(rig.follow.status == .off)
        #expect(rig.follow.choice.providers == ["claude"])
    }

    @Test func aRefreshNoticesThatTheActivityEnded() async throws {
        try await follow(["claude": 20])
        rig.client.dismissAll()

        await rig.repository.refresh()

        #expect(rig.follow.status == .stoppedBySystem)
        #expect(rig.client.updates.isEmpty)
    }

    @Test func activityNobodyFollowsIsRemovedAtLaunch() async throws {
        try await follow(["claude": 20])
        rig.defaults.removeObject(forKey: FollowStorage.choiceKey)
        rig.relaunch()

        await rig.follow.resume()

        #expect(rig.client.running.isEmpty)
        #expect(rig.follow.status == .off)
        #expect(rig.follow.choice.providers == ["claude"])
    }

    @Test func stopRemovesTheActivityAndRemembersTheChoice() async throws {
        try await follow(["claude": 20])

        await rig.follow.stop()

        #expect(rig.client.running.isEmpty)
        #expect(rig.follow.status == .off)
        #expect(rig.defaults.object(forKey: FollowStorage.choiceKey) == nil)
        rig.relaunch()
        await rig.follow.resume()
        #expect(rig.follow.status == .off)
        #expect(rig.follow.choice.providers == ["claude"])
    }

    @Test func stopWhileStartingStartsNothing() async throws {
        try rig.publish(["claude": 20])
        let gate = Gate()
        rig.account.holdNextAnswer(at: gate)
        let start = Task { await rig.start("claude") }
        await gate.waitUntilReached()

        await rig.follow.stop()
        await gate.open()

        #expect(await start.value == .cancelled)
        #expect(rig.client.started.isEmpty)
        #expect(rig.follow.status == .off)
    }

    @Test func stopDoesNotWaitForTheAccount() async throws {
        try await follow(["claude": 20])
        let gate = Gate()
        rig.account.holdNextAnswer(at: gate)
        let resume = Task { await rig.follow.resume() }
        await gate.waitUntilReached()

        await rig.follow.stop()

        #expect(rig.client.running.isEmpty)
        await gate.open()
        await resume.value
        #expect(rig.follow.status == .off)
        #expect(rig.client.updates.isEmpty)
    }
}

@MainActor @Suite(.endsAHang)
struct FollowFeatureTests {
    @Test func disabledFeatureStartsAndUpdatesNothing() async throws {
        let rig = try FollowRig()
        try rig.publish(["claude": 20])
        #expect(await rig.start("claude") == .started)
        let lookups = (rig.client.lookups, rig.account.lookupCount)
        rig.relaunch(isEnabled: false)
        try rig.publish(["claude": 82])

        await rig.follow.resume()
        await rig.repository.refresh()
        #expect(await rig.start("claude") == .failed)

        #expect(rig.client.started.count == 1)
        #expect(rig.client.updates.isEmpty)
        #expect(rig.client.lookups == lookups.0)
        #expect(rig.account.lookupCount == lookups.1)
    }

    @Test func featureIsOff() {
        #expect(!FollowFeature.isEnabled)
        #expect(!FollowFeature.isOn(arguments: ["Nisab"]))
    }
}
