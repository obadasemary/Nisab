import Foundation
import NisabCore
import Testing
@testable import Nisab

@MainActor @Suite(.endsAHang)
struct FollowLookSettingsTests {
    private static let key = "follow.settings"
    private static let look = FollowLook(shows: .week, compact: .rings, besideOne: .nothing, layout: .columns)

    private func following(_ providers: String...) async throws -> FollowRig {
        let rig = try FollowRig()
        try rig.publish(Dictionary(uniqueKeysWithValues: providers.map { ($0, 20.0) }))
        #expect(await rig.follow.start(FollowChoice(providers)) { await rig.repository.newFollowReadings() } == .started)
        return rig
    }

    @Test func whoChangedNothingHasTheDefaultLook() async throws {
        let rig = try FollowRig()
        rig.defaults.set(Data(#"{"announce":"both","timing":"everyReset","oldReadingShows":"readingTime"}"#.utf8), forKey: Self.key)
        rig.relaunch()
        #expect(rig.follow.settings == FollowSettings(timing: .everyReset, oldReadingShows: .readingTime))
        #expect(rig.follow.settings.look == FollowLook())
    }

    @Test func theLookIsSaved() async throws {
        let rig = try FollowRig()
        await rig.follow.change(FollowSettings(look: Self.look)).value
        rig.relaunch()
        #expect(rig.follow.settings.look == Self.look)
    }

    @Test func aBrokenLookKeepsTheOtherSettings() throws {
        let rig = try FollowRig()
        rig.defaults.set(Data(#"{"announce":"notification","look":{"shows":"month","compact":"rings"}}"#.utf8), forKey: Self.key)
        rig.relaunch()
        #expect(rig.follow.settings == FollowSettings(announce: .notification, look: FollowLook(compact: .rings)))
        rig.defaults.set(Data(#"{"announce":"notification","look":7}"#.utf8), forKey: Self.key)
        rig.relaunch()
        #expect(rig.follow.settings == FollowSettings(announce: .notification))
    }

    @Test(arguments: [["claude"], ["claude", "codex", "cursor"]])
    func aChangedLookUpdatesTheRunningActivityOnce(_ providers: [String]) async throws {
        let rig = try FollowRig()
        try rig.publish(Dictionary(uniqueKeysWithValues: providers.map { ($0, 20.0) }))
        #expect(await rig.follow.start(FollowChoice(providers)) { await rig.repository.newFollowReadings() } == .started)
        let before = try #require(rig.client.running.first)

        await rig.follow.change(FollowSettings(look: Self.look)).value
        #expect(rig.client.updates.count == 1)
        let after = try #require(rig.client.running.first)
        #expect(after.id == before.id)
        #expect(after.startedAt == before.startedAt)
        #expect(after.state.look == Self.look)
        #expect(after.state.rows == before.state.rows)

        await rig.follow.change(FollowSettings(announce: .notification, look: Self.look)).value
        #expect(rig.client.updates.count == 1)

        await rig.follow.change(FollowSettings()).value
        #expect(rig.client.running.first?.state.look == FollowLook())
    }

    @Test func theLookStaysWithNewReadings() async throws {
        let rig = try await following("claude")
        await rig.follow.change(FollowSettings(look: Self.look)).value
        rig.advance(300)
        try rig.publish(["claude": 40])
        await rig.repository.refresh()
        #expect(rig.client.updates.last?.used == ["claude": 40])
        #expect(rig.client.updates.last?.look == Self.look)
    }

    @Test func aNewActivityStartsWithTheLook() async throws {
        let rig = try FollowRig()
        await rig.follow.change(FollowSettings(look: Self.look)).value
        try rig.publish(["claude": 20])
        #expect(await rig.start("claude") == .started)
        #expect(rig.client.running.map(\.state.look) == [Self.look])
    }

    @Test func rowsHeldBackKeepTheLook() async throws {
        let rig = try await following("claude", "codex")
        await rig.follow.change(FollowSettings(look: Self.look)).value
        rig.setPatience(.zero)
        let gate = Gate()
        rig.account.holdNextAnswer(at: gate)
        rig.advance(300)
        try rig.publish(["claude": 40], failed: ["codex"])
        let refresh = Task { await rig.repository.refresh() }
        await eventually { rig.client.updates.last?.providers == ["claude"] }
        #expect(rig.client.updates.last?.look == Self.look)
        await gate.open()
        _ = await refresh.value
        #expect(rig.client.updates.last?.providers == ["claude", "codex"])
        #expect(rig.client.updates.last?.look == Self.look)
    }

    @Test func theSampleHasItsOwnLook() async throws {
        let rig = try ReturnRig()
        try await rig.follow("claude")
        rig.mode.start()
        #expect(await rig.mode.startFollowing(FollowChoice(["claude"])) == .started)
        await rig.mode.sampleFollow.change(FollowSettings(look: Self.look)).value
        #expect(rig.rig.client.updates.map(\.look) == [Self.look])
        #expect(rig.rig.follow.settings.look == FollowLook())
    }

    @Test func resettingKeepsHowReturnsAreAnnounced() {
        let changed = FollowSettings(announce: .liveActivity, timing: .everyReset, oldReadingShows: .readingTime, look: Self.look)
        #expect(changed.withDefaultLook == FollowSettings(announce: .liveActivity, timing: .everyReset))
        #expect(!changed.hasDefaultLook)
        #expect(changed.withDefaultLook.hasDefaultLook)
        #expect(!FollowSettings(oldReadingShows: .readingTime).hasDefaultLook)
        #expect(FollowSettings(announce: .notification).hasDefaultLook)
    }
}
