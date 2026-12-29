import CloudKit
import Foundation
import NisabCore
import Testing
import UserNotifications
@testable import Nisab

@MainActor @Suite(.endsAHang)
struct AccountChangeRegistrationTests {
    private let rig: FollowRig
    private let account = FakeAccount()
    private let store = FakeAlertStore()
    private let registered = CallCounter()
    private let registrar: PushRegistrar

    init() throws {
        rig = try FollowRig()
        try rig.publish(["claude": 20])
        store.saveSubscriptions(in: account)
        registrar = PushRegistrar(
            store: store, account: { [account] in try await account.answer() },
            registerForRemoteNotifications: { [registered] in registered.count += 1 }, unregisterForRemoteNotifications: {}
        )
    }

    private func mode(_ center: FakeNotificationCenter = FakeNotificationCenter(status: .authorized)) -> DemoMode {
        rig.mode(permission: NotificationPermission(client: center) { [registrar] in await registrar.register() }, registrar: registrar)
    }

    @Test func aNewAccountGetsItsOwnSubscription() async {
        let center = FakeNotificationCenter(status: .authorized)
        let live = mode(center).live
        await live.permission.refresh()

        account.signIn("B")
        await live.accountChanged()

        #expect(store.subscribedAccounts == ["A", "B"])
        #expect(registrar.subscriptionSaved)
        #expect(center.requests == 0)
    }

    @Test func aChangeWithoutAWindowReachesTheRegistrar() async {
        let notifications = NotificationCenter()
        let live = mode().live
        let observer = AccountWiring(live: live).connect(to: notifications)
        defer { notifications.removeObserver(observer) }
        await live.permission.refresh()

        account.signIn("B")
        notifications.post(name: .CKAccountChanged, object: nil)
        await untilRegistered(2)
        _ = await registrar.save?.value

        #expect(store.subscribedAccounts == ["A", "B"])
    }

    @Test func aMissedChangeIsNoticedWhenTheAppOpens() async {
        await registrar.register()
        account.signIn("B")

        #expect(await registrar.register())

        #expect(store.subscribedAccounts == ["A", "B"])
    }

    @Test(arguments: [true, false])
    func aChangeDuringASaveSavesForTheNewAccount(isNoticed: Bool) async {
        let gate = Gate()
        store.holdSubscriptionSaves(at: gate)
        let first = Task { await registrar.register() }
        await gate.waitUntilReached()

        account.signIn("B")
        let change = isNoticed ? Task { await mode().live.accountChanged() } : nil
        if isNoticed { await untilRegistered(2) }
        await gate.open()

        #expect(await first.value)
        await change?.value
        #expect(store.subscribedAccounts == ["A", "B"])
    }

    @Test func aChangeDuringTheLookupSavesOnlyForTheNewAccount() async {
        let gate = Gate()
        account.holdNextAnswer(at: gate)
        let first = Task { await registrar.register() }
        await gate.waitUntilReached()

        account.signIn("B")
        registrar.accountChanged()
        await gate.open()

        #expect(await first.value)
        #expect(store.subscribedAccounts == ["B"])
    }

    @Test func anAccountFoundOnlyAfterTheSaveIsNotTakenAsSaved() async {
        let lookup = Gate()
        let save = Gate()
        account.signIn(nil)
        account.holdNextAnswer(at: lookup)
        store.holdSubscriptionSaves(at: save)
        let first = Task { await registrar.register() }
        await lookup.waitUntilReached()
        account.signIn("A")
        await lookup.open()
        await save.waitUntilReached()
        account.signIn("B")
        await save.open()
        #expect(await first.value)

        registrar.accountChanged()
        await registrar.register()

        #expect(store.subscribedAccounts == ["A", "B"])
    }

    @Test func aFailedSaveIsTriedAgainForTheAccountThatArrivedMeanwhile() async {
        let gate = Gate()
        store.holdSubscriptionSaves(at: gate)
        account.signIn(nil)
        let first = Task { await registrar.register() }
        await gate.waitUntilReached()

        account.signIn("B")
        registrar.accountChanged()
        await gate.open()

        #expect(await first.value)
        #expect(store.subscribedAccounts == ["B"])
    }

    @Test func theSameAccountIsNotSavedAgain() async {
        let live = mode().live
        await live.permission.refresh()

        await live.accountChanged()
        await live.accountChanged()

        #expect(store.subscriptionSaveAttempts == 1)
        #expect(registrar.subscriptionSaved)
    }

    @Test func aNoticeForTheSameAccountDuringASaveDoesNotSaveAgain() async {
        let gate = Gate()
        store.holdSubscriptionSaves(at: gate)
        let first = Task { await registrar.register() }
        await gate.waitUntilReached()
        registrar.accountChanged()
        await gate.open()

        #expect(await first.value)
        #expect(store.subscriptionSaveAttempts == 1)
        #expect(registrar.subscriptionSaved)
    }

    @Test func anUnknownAccountKeepsTheSavedSubscription() async {
        await registrar.register()
        account.signIn(nil)

        #expect(await registrar.register())

        #expect(store.subscriptionSaveAttempts == 1)
    }

    @Test(arguments: ["A", "B"])
    func aChangeWithoutAnAnswerIsCheckedAgain(next: String) async {
        let live = mode().live
        await live.permission.refresh()
        account.signIn(nil)
        await live.accountChanged()
        #expect(!registrar.subscriptionSaved)

        account.signIn(next)
        await live.permission.refresh()

        #expect(registrar.subscriptionSaved)
        #expect(store.subscribedAccounts == (next == "A" ? ["A"] : ["A", "B"]))
    }

    @Test func aFailedSaveForTheNewAccountIsTriedAgain() async {
        let live = mode().live
        await live.permission.refresh()
        account.signIn("B")
        store.failSubscriptionSaves(with: FakeAlertStoreError(message: "offline"))
        await live.accountChanged()
        #expect(!registrar.subscriptionSaved)
        #expect(live.permission.deliveryFailed)
        store.stopFailingSubscriptionSaves()

        await live.permission.refresh()

        #expect(store.subscribedAccounts == ["A", "B"])
        #expect(!live.permission.deliveryFailed)
    }

    @Test(arguments: [UNAuthorizationStatus.denied, .notDetermined])
    func aChangeWithoutPermissionDoesNothing(_ status: UNAuthorizationStatus) async {
        let center = FakeNotificationCenter(status: status)

        await mode(center).live.accountChanged()

        #expect(registered.count == 0)
        #expect(store.subscriptionSaveAttempts == 0)
        #expect(center.requests == 0)
    }

    @Test func followingInTheNewAccountWithoutPermissionSavesForIt() async {
        let mode = mode(FakeNotificationCenter(status: .denied))
        let registration = FollowRegistration(registrar: registrar, permission: mode.live.permission, defaults: rig.defaults)
        registration.connect(to: rig.follow)
        #expect(await rig.start("claude") == .started)
        await registration.saving?.value
        account.signIn("B")
        rig.account.signIn("B")
        await mode.live.accountChanged()
        await rig.follow.checkAccount()
        #expect(store.subscribedAccounts == ["A"])

        #expect(await rig.start("claude") == .started)
        await registration.saving?.value

        #expect(store.subscribedAccounts == ["A", "B"])
    }

    @Test func demoModeSavesNothingUntilItEnds() async {
        let mode = mode()
        await mode.live.permission.refresh()
        mode.start()
        #expect(mode.isOn)

        account.signIn("B")
        await mode.live.accountChanged()
        await mode.live.permission.refresh()
        #expect(store.subscribedAccounts == ["A"])

        mode.stop()
        await mode.leaving?.value
        #expect(store.subscribedAccounts == ["A", "B"])
    }

    @Test(arguments: [true, false])
    func aSaveHeldByDemoModeRunsWithoutPermissionWhileFollowing(stopsFollowing: Bool) async {
        let mode = mode(FakeNotificationCenter(status: .denied))
        let registration = FollowRegistration(registrar: registrar, permission: mode.live.permission, defaults: rig.defaults)
        registration.connect(to: rig.follow)
        store.failSubscriptionSaves(with: FakeAlertStoreError(message: "offline"))
        #expect(await rig.start("claude") == .started)
        await registration.saving?.value
        store.stopFailingSubscriptionSaves()
        mode.start()
        await rig.follow.resume()
        await registration.saving?.value
        #expect(store.subscribedAccounts.isEmpty)
        if stopsFollowing { await rig.follow.stop() }

        mode.stop()
        await mode.leaving?.value

        #expect(store.subscribedAccounts == (stopsFollowing ? [] : ["A"]))
    }

    @Test func demoModeStartedDuringASaveStopsTheNextOne() async {
        let mode = mode()
        let gate = Gate()
        store.holdSubscriptionSaves(at: gate)
        let first = Task { await mode.live.permission.refresh() }
        await gate.waitUntilReached()
        mode.start()
        account.signIn("B")
        registrar.accountChanged()
        await gate.open()
        await first.value
        #expect(store.subscribedAccounts == ["A"])

        mode.stop()
        await mode.leaving?.value
        #expect(store.subscribedAccounts == ["A", "B"])
    }

    @Test func demoModeWithoutAChangeSavesNothingAfterIt() async {
        let mode = mode()
        await mode.live.permission.refresh()
        mode.start()
        await mode.live.permission.refresh()
        mode.stop()
        await mode.leaving?.value

        #expect(store.subscriptionSaveAttempts == 1)
    }

    private func untilRegistered(_ count: Int) async {
        for _ in 0..<1_000 where registered.count < count { await Task.yield() }
        #expect(registered.count == count)
    }
}
