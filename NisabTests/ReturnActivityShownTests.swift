import CloudKit
import Foundation
import NisabCore
import Testing
@testable import Nisab

@MainActor @Suite(.serialized, .endsAHang)
struct ReturnActivityShownTests {
    private typealias Usage = ReturnRig.Usage

    @Test(arguments: [false, true])
    func newReadingEndsTheReturn(_ relaunches: Bool) async throws {
        let rig = try await ReturnActivityTests.following("claude", "codex")
        for name in ["claude", "codex"] { rig.center.deliver(name) }
        if relaunches { rig.relaunch() }
        rig.isActive = false
        try await rig.read(["claude": Usage(used: 3, resetsIn: 25_200)], failed: ["codex"], after: 7_320)
        #expect(rig.rig.client.returns.map(\.item) == [ReturnRig.item("codex")])
    }

    @Test func aReadingThatStillShowsTheLastSessionKeepsTheReturn() async throws {
        let rig = try await ReturnActivityTests.following("claude")
        rig.center.deliver("claude")
        rig.isActive = false
        try rig.publish(["claude": Usage(used: 3, resetsIn: 25_200)], at: ReturnRig.reset - 30)
        rig.rig.advance(7_202)
        await rig.rig.repository.refresh()
        await rig.returns?.plan()
        #expect(rig.rig.client.returns.count == 1)
        try await rig.read(["claude": Usage(used: 100)], after: 60)
        #expect(rig.rig.client.returns.count == 1)
        #expect(rig.rig.client.scheduled.count == 1)
    }

    @Test func aLateReturnEndsWhenTheAppIsOpened() async throws {
        let rig = try await ReturnActivityTests.following("claude")
        rig.center.deliver("claude")
        rig.rig.advance(7_260)
        await rig.returns?.plan()
        #expect(rig.rig.client.returns.count == 1)

        rig.isActive = false
        rig.rig.advance(3_600)
        rig.relaunch()
        await rig.returns?.plan()
        #expect(rig.rig.client.returns.count == 1)

        rig.isActive = true
        await rig.returns?.plan()
        #expect(rig.rig.client.returns.isEmpty)
    }

    @Test func aReturnThatIOSEndedIsRemoved() async throws {
        let rig = try await ReturnActivityTests.following("claude")
        rig.center.deliver("claude")
        rig.rig.client.dismissReturns()
        rig.rig.client.seed(ReturnActivity(id: "earlier", item: ReturnRig.item(), relevance: 100, hasSound: false, hasEnded: true))
        rig.isActive = false
        rig.rig.advance(7_260)
        await rig.returns?.plan()
        #expect(rig.rig.client.returns.isEmpty)
    }

    @Test func aMacAlertBeforeTheReturnEndsTheActivity() async throws {
        let rig = try await ReturnActivityTests.following("claude", sound: .activity)
        rig.isActive = false
        rig.rig.advance(7_190)
        rig.rig.cloud.failFetches(with: CKError(.networkUnavailable))
        _ = await AppDelegateBackgroundTests.deliver(ReturnRig.resetPayload(), to: rig.delegate)
        #expect(rig.rig.client.returns.isEmpty)
        #expect(rig.sounds() == 0)
        #expect(rig.macAlertHasSound())
    }

    @Test func theMacAlertEndsAShownReturnWithoutANewReading() async throws {
        let rig = try await ReturnActivityTests.following("claude")
        rig.center.deliver("claude")
        rig.isActive = false
        rig.rig.advance(7_260)
        rig.rig.cloud.failFetches(with: CKError(.networkUnavailable))
        await rig.returns?.plan()
        #expect(rig.rig.client.returns.count == 1)
        _ = await AppDelegateBackgroundTests.deliver(ReturnRig.resetPayload(), to: rig.delegate)
        #expect(rig.rig.client.returns.isEmpty)
        #expect(!rig.macAlertHasSound())
    }
}
