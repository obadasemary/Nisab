import CloudKit
import Foundation
import NisabCore
import Testing
@testable import Nisab

@MainActor @Suite(.endsAHang)
struct FollowEarlyEndTests {
    private let rig: FollowRig

    init() async throws {
        rig = try FollowRig()
        try rig.publish(["claude": 20])
        #expect(await rig.start("claude") == .started)
        rig.advance(300)
    }

    @Test func aTemporarySignInErrorKeepsFollowing() async throws {
        rig.signOut.isConfirmed = false
        rig.cloud.failFetches(with: CKError(.notAuthenticated))
        await rig.repository.refresh()
        #expect(rig.follow.status == .following)
        #expect(rig.client.running.count == 1)

        rig.cloud.failFetches(with: nil)
        try rig.publish(["claude": 82])
        await rig.repository.refresh()
        #expect(rig.client.updates.last?.used == ["claude": 82])
    }

    @Test func aSignOutThatIsConfirmedStillEndsFollowing() async throws {
        rig.signOut.isConfirmed = false
        rig.cloud.failFetches(with: CKError(.notAuthenticated))
        await rig.repository.refresh()
        #expect(rig.client.running.count == 1)

        rig.signOut.isConfirmed = true
        await rig.repository.refresh()

        #expect(rig.client.running.isEmpty)
        #expect(rig.follow.status == .off)
        #expect(rig.defaults.object(forKey: FollowStorage.choiceKey) == nil)
    }

    @Test func aSlowSignOutCheckDoesNotEndFollowingAfterANewerReading() async throws {
        let gate = Gate()
        rig.signOut.gate = gate
        rig.cloud.failFetches(with: CKError(.notAuthenticated))
        let slow = Task { await rig.repository.refresh() }
        await gate.waitUntilReached()
        rig.cloud.failFetches(with: nil)
        try rig.publish(["claude": 82])
        await rig.repository.refresh()
        await gate.open()
        _ = await slow.value

        #expect(rig.follow.status == .following)
        #expect(rig.client.updates.last?.used == ["claude": 82])
    }

    @Test func aListThatIsEmptyOnceDoesNotEndFollowing() async throws {
        let listed = rig.client.running
        rig.client.dismissAll()
        rig.relaunch()
        await rig.follow.resume()
        #expect(rig.follow.status == .stoppedBySystem)

        listed.forEach(rig.client.seed)
        try rig.publish(["claude": 82])
        await rig.repository.refresh()

        #expect(rig.follow.status == .following)
        #expect(rig.client.removed.isEmpty)
        #expect(rig.client.updates.last?.used == ["claude": 82])
    }
}
