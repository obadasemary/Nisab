import CloudKit
import Foundation
import NisabCore
import Testing
import UserNotifications
@testable import Nisab

@MainActor @Suite(.serialized, .endsAHang)
struct ReturnActivityTests {
    private typealias Usage = ReturnRig.Usage

    nonisolated private static let choices = [ReturnSound.activity, .notification]
    nonisolated private static let names = ["claude", "codex", "droid", "gemini", "zai"]

    static func following(
        _ providers: String..., sound: ReturnSound = .choice, prepare: (ReturnRig) -> Void = { _ in }
    ) async throws -> ReturnRig {
        let rig = try ReturnRig(sound: sound)
        prepare(rig)
        try rig.publish(Dictionary(uniqueKeysWithValues: providers.map { ($0, Usage()) }))
        #expect(await rig.mode.startFollowing(FollowChoice(providers)) == .started)
        return rig
    }

    private static func usages(_ usage: (Int) -> Usage) -> [String: Usage] {
        Dictionary(uniqueKeysWithValues: names.enumerated().map { ($1, usage($0)) })
    }

    @Test func activityChoiceSoundsOnlyTheActivity() async throws {
        let rig = try await Self.following("claude", sound: .activity)
        #expect(rig.rig.client.returns.map(\.item) == [ReturnRig.item()])
        #expect(rig.rig.client.returns.map(\.hasSound) == [true])
        #expect(rig.center.requests.map(\.hasSound) == [false])
        #expect(rig.saved.pending.map(\.item) == [ReturnRig.item()])
    }

    @Test func notificationChoiceSoundsOnlyTheNotification() async throws {
        #expect(ReturnSound.choice == .notification)
        let rig = try await Self.following("claude", sound: .notification)
        #expect(rig.rig.client.returns.map(\.hasSound) == [false])
        #expect(rig.center.requests.map(\.hasSound) == [true])
        #expect(rig.center.added.count == 1)
    }

    @Test(arguments: choices)
    func anotherPlanChangesNothing(_ sound: ReturnSound) async throws {
        let rig = try await Self.following("claude", sound: sound)
        let added = rig.center.added.count
        for isActive in [true, false] {
            rig.isActive = isActive
            await rig.returns?.plan()
        }
        #expect(rig.center.added.count == added)
        #expect(rig.rig.client.scheduled.count == 1)
        #expect(rig.rig.client.endedReturns.isEmpty)
    }

    @Test(arguments: choices)
    func backgroundUsesTheNotificationWithSound(_ sound: ReturnSound) async throws {
        let rig = try await Self.following("claude", sound: sound) { $0.isActive = false }
        #expect(rig.rig.client.scheduled.isEmpty)
        #expect(rig.center.requests.map(\.hasSound) == [true])

        rig.isActive = true
        await rig.returns?.plan()
        #expect(rig.rig.client.returns.map(\.item) == [ReturnRig.item()])
        #expect(rig.sounds() == 1)
    }

    @Test(arguments: choices, [false, true])
    func refusedActivitySoundsTheNotification(_ sound: ReturnSound, _ isOff: Bool) async throws {
        let rig = try await Self.following("claude", sound: sound)
        rig.rig.client.dismissReturns()
        if isOff { rig.rig.client.allow(false) } else { rig.rig.client.refuseReturns("claude") }
        await rig.returns?.plan()
        #expect(rig.rig.client.returns.isEmpty)
        #expect(rig.center.requests.map(\.hasSound) == [true])
        #expect(rig.saved.pending.count == 1)
        #expect(await rig.reminderResets().isEmpty)
    }

    @Test(arguments: choices)
    func anActivityThatIsGoneGivesTheSoundBackInTheBackground(_ sound: ReturnSound) async throws {
        let rig = try await Self.following("claude", "codex", sound: sound)
        rig.isActive = false
        rig.rig.client.dismissReturns()
        rig.rig.client.seed(ReturnActivity(id: "earlier", item: ReturnRig.item("codex"), relevance: 25, hasSound: sound == .activity))
        try await rig.read(["claude": Usage(), "codex": Usage()])
        #expect(rig.sounds() == 1)
        #expect(rig.sounds("codex") == 1)
        #expect(rig.center.requests.first { $0.item.provider == "claude" }?.hasSound == true)
    }

    @Test(arguments: choices)
    func fiveReturnsWithTwoRefusedEachHaveOneSound(_ sound: ReturnSound) async throws {
        let rig = try ReturnRig(sound: sound)
        rig.rig.client.limitReturns(to: 3)
        try rig.publish(Self.usages { Usage(resetsIn: 7_200 + TimeInterval($0 * 10)) })
        #expect(await rig.mode.startFollowing(FollowChoice(Self.names)) == .started)

        #expect(rig.rig.client.returns.map(\.item.provider) == ["claude", "codex", "droid"])
        #expect(rig.center.pending.map(\.provider) == Self.names)
        for name in Self.names { #expect(rig.sounds(name) == 1, "\(name)") }
        let loud = rig.center.requests.filter(\.hasSound).map(\.item.provider).sorted()
        #expect(loud == (sound == .activity ? ["gemini", "zai"] : Self.names))
        #expect(await rig.reminderResets().isEmpty)
    }

    @Test func theFirstReturnGetsAPlaceBeforeLaterOnes() async throws {
        let rig = try ReturnRig()
        rig.rig.client.limitReturns(to: 2)
        try await rig.follow("claude", "codex", "zai", usages: [
            "claude": Usage(resetsIn: 12_000), "codex": Usage(resetsIn: 9_000), "zai": Usage(resetsIn: 7_200),
        ])
        #expect(rig.rig.client.scheduled.map(\.item.provider) == ["zai", "codex"])
    }

    @Test(arguments: choices)
    func anEarlierReturnTakesThePlaceOfTheLastOne(_ sound: ReturnSound) async throws {
        let rig = try ReturnRig(sound: sound)
        rig.rig.client.limitReturns(to: 2)
        let later = ["claude": Usage(resetsIn: 12_000), "codex": Usage(resetsIn: 9_000), "zai": Usage(used: 40)]
        try await rig.follow("claude", "codex", "zai", usages: later)
        #expect(rig.rig.client.returns.map(\.item.provider) == ["claude", "codex"])

        try await rig.read(later.merging(["zai": Usage(used: 90)]) { $1 })
        #expect(rig.rig.client.returns.map(\.item.provider) == ["codex", "zai"])
        for name in ["claude", "codex", "zai"] { #expect(rig.sounds(name) == 1, "\(name)") }

        let ended = rig.rig.client.endedReturns
        await rig.returns?.plan()
        #expect(rig.rig.client.endedReturns == ended)
        #expect(rig.rig.client.returns.map(\.item.provider) == ["codex", "zai"])
    }

    @Test func aRefusalForAnotherReasonTakesNoPlace() async throws {
        let rig = try await Self.following("claude", "codex") { $0.rig.client.refuseReturns("claude") }
        try await rig.read(["claude": Usage(resetsIn: 6_000), "codex": Usage()])
        #expect(rig.rig.client.returns.map(\.item.provider) == ["codex"])
        #expect(rig.rig.client.endedReturns.isEmpty)
    }

    @Test(arguments: choices)
    func severalReturnsInTheSameMinuteAllKeepTheirActivity(_ sound: ReturnSound) async throws {
        let rig = try ReturnRig(sound: sound)
        try rig.publish(Self.usages { _ in Usage() })
        #expect(await rig.mode.startFollowing(FollowChoice(Self.names)) == .started)
        #expect(rig.rig.client.returns.map(\.item) == Self.names.map { ReturnRig.item($0) })
        for name in Self.names { #expect(rig.sounds(name) == 1, "\(name)") }
    }

    @Test(arguments: choices)
    func aRefusedNotificationLeavesNoActivity(_ sound: ReturnSound) async throws {
        let rig = try await Self.following("claude", sound: sound)
        rig.center.refuse("claude")
        try await rig.read(["claude": Usage(resetsIn: 9_000)])
        #expect(rig.rig.client.returns.isEmpty)
        #expect(rig.center.pending.isEmpty)
        #expect(await rig.reminderResets() == [ReturnRig.start + 9_000])
        rig.rig.advance(9_000)
        #expect(rig.macAlertHasSound(at: ReturnRig.start + 9_000))
    }

    @Test func aNotificationThatCannotBecomeSilentKeepsTheOnlySound() async throws {
        let rig = try ReturnRig(sound: .activity)
        rig.center.refuseSilence()
        try await rig.follow("claude")
        #expect(rig.rig.client.returns.isEmpty)
        #expect(rig.center.requests.map(\.hasSound) == [true])
        #expect(rig.saved.pending.count == 1)
    }

    @Test(arguments: choices, [false, true])
    func anActivityFromAnEarlierLaunchIsAdopted(_ sound: ReturnSound, _ changesSound: Bool) async throws {
        let rig = try await Self.following("claude", sound: sound)
        if changesSound { rig.sound = sound == .activity ? .notification : .activity }
        rig.relaunch()
        rig.isActive = false
        await rig.mode.resumeFollowing()
        await rig.returns?.plan()
        #expect(rig.rig.client.scheduled.count == 1)
        #expect(rig.sounds() == 1)

        rig.isActive = true
        await rig.returns?.plan()
        #expect(rig.rig.client.returns.map(\.hasSound) == [rig.sound == .activity])
        #expect(rig.sounds() == 1)
        #expect(rig.rig.client.scheduled.count == (changesSound ? 2 : 1))
    }

    @Test func aWaitingActivityWithoutASavedReturnIsEnded() async throws {
        let rig = try ReturnRig()
        rig.rig.client.seed(ReturnActivity(id: "earlier", item: ReturnRig.item(), relevance: 100, hasSound: false))
        rig.rig.client.seed(ReturnActivity(id: "shown", item: ReturnRig.item("codex", at: ReturnRig.start - 60), relevance: 100, hasSound: false))
        rig.isActive = false
        await rig.returns?.plan()
        #expect(rig.rig.client.returns.isEmpty)
    }

    @Test(arguments: [0, 5] as [TimeInterval], [false, true])
    func twoWaitingActivitiesForOneReturnBecomeOne(_ shift: TimeInterval, _ hasSound: Bool) async throws {
        let rig = try await Self.following("claude", sound: .activity)
        rig.rig.client.seed(ReturnActivity(id: "earlier", item: ReturnRig.item(at: ReturnRig.reset + shift), relevance: 25, hasSound: hasSound))
        rig.isActive = false
        await rig.returns?.plan()
        #expect(rig.rig.client.returns.count == 1)
        #expect(rig.sounds() == 1)
    }

    @Test func rankFollowsTheNumberOfProviders() async throws {
        let rig = try await Self.following("claude")
        #expect(rig.rig.client.returns.map(\.relevance) == [100])
        #expect(SystemActivityClient.relevance == 50)

        try await rig.read(["claude": Usage(), "codex": Usage(used: 10)])
        #expect(await rig.mode.startFollowing(FollowChoice(["codex", "claude"])) == .started)
        #expect(rig.rig.client.returns.map(\.relevance) == [25])
        #expect(await rig.mode.startFollowing(FollowChoice(["claude"])) == .started)
        #expect(rig.rig.client.returns.map(\.relevance) == [100])
        #expect(rig.sounds() == 1)
    }

    @Test func demoSchedulesNothing() async throws {
        let rig = try ReturnRig()
        rig.mode.start()
        #expect(await rig.mode.startFollowing(FollowChoice(DemoData.providers)) == .started)
        await rig.mode.resumeFollowing()
        await rig.returns?.plan()
        #expect(rig.mode.session?.returns == nil)
        #expect(rig.rig.client.scheduled.isEmpty)
        #expect(rig.center.added.isEmpty)
        #expect(rig.saved == AnnouncedReturns())
    }

    @Test func onlyThePictureTestsAskForAPreview() {
        #expect(ReturnPreview.seconds().isEmpty)
        #expect(ReturnPreview.seconds(arguments: ["-NisabReturnPreview"]).isEmpty)
        #expect(ReturnPreview.seconds(arguments: ["-NisabReturnPreview", "12,-1200"]) == [12, -1_200])
    }

    @Test func withTheFeatureOffNothingIsScheduled() async throws {
        #expect(!FollowFeature.isEnabled)
        let rig = try ReturnRig(isEnabled: false)
        try rig.publish(["claude": Usage()])
        await rig.rig.repository.refresh()
        #expect(rig.returns == nil)
        #expect(rig.rig.client.scheduled.isEmpty)
    }

    @Test func silentSoundIsInTheAppBundle() throws {
        let url = try #require(Bundle.main.url(forResource: SystemActivityClient.silence, withExtension: nil))
        let data = try Data(contentsOf: url)
        #expect(data.starts(with: Data("caff".utf8)))
        #expect(data.count > 10_000)
    }

    @Test func theNotificationKeepsItsSoundThroughTheSystem() {
        for hasSound in [false, true] {
            let request = ReturnRequest(ReturnRig.item(), hasSound: hasSound)
            let notification = SystemReturnCenter.notification(for: request, now: ReturnRig.start)
            #expect((notification.content.sound == nil) == !hasSound)
            #expect(SystemReturnCenter.request(from: notification) == request)
        }
    }
}
