import CloudKit
import Foundation
import NisabCore
import Testing
import UserNotifications
@testable import Nisab

@MainActor @Suite(.endsAHang)
struct FollowRegistrationTests {
    private let rig: FollowRig
    private let store = FakeAlertStore()
    private let registered = CallCounter()
    private let unregistered = CallCounter()

    init() throws {
        rig = try FollowRig()
        try rig.publish(["claude": 20, "codex": 30])
    }

    @discardableResult
    private func connect(_ center: FakeNotificationCenter) -> NotificationPermission {
        let registrar = PushRegistrar(store: store) { [registered] in
            registered.count += 1
        } unregisterForRemoteNotifications: { [unregistered] in
            unregistered.count += 1
        }
        let permission = NotificationPermission(client: center) { await registrar.register() }
        registration = FollowRegistration(registrar: registrar, permission: permission, defaults: rig.defaults)
        registration?.connect(to: rig.follow)
        return permission
    }

    private final class Box { var registration: FollowRegistration? }
    private let box = Box()
    private var registration: FollowRegistration? {
        get { box.registration }
        nonmutating set { box.registration = newValue }
    }

    private func relaunch(_ center: FakeNotificationCenter, isEnabled: Bool = true) async {
        rig.relaunch(isEnabled: isEnabled)
        connect(center)
        await rig.follow.resume()
        await registration?.saving?.value
    }

    private func start() async {
        #expect(await rig.start("claude") == .started)
        await registration?.saving?.value
    }

    @Test(arguments: [UNAuthorizationStatus.denied, .notDetermined])
    func followingRegistersWithoutPermission(_ status: UNAuthorizationStatus) async {
        let center = FakeNotificationCenter(status: status)
        let permission = connect(center)

        await start()

        #expect(registered.count == 1)
        #expect(store.savedSubscriptionIDs == ["alert-created"])
        #expect(center.requests == 0)
        #expect(permission.state == .unknown)
    }

    @Test func changingTheChoiceDoesNotRegisterAgain() async {
        connect(FakeNotificationCenter(status: .denied))
        await start()
        #expect(await rig.start("codex", "claude") == .started)
        await rig.repository.refresh()
        #expect(registered.count == 1)
        #expect(unregistered.count == 0)
    }

    @Test func eachLaunchRegistersAgainWhileFollowing() async {
        let center = FakeNotificationCenter(status: .denied)
        connect(center)
        await start()

        await relaunch(center)

        #expect(registered.count == 2)
        #expect(unregistered.count == 0)
    }

    @Test func aFailedSubscriptionIsTriedAgainWhenTheAppOpens() async {
        store.failSubscriptionSaves(with: FakeAlertStoreError(message: "offline"))
        connect(FakeNotificationCenter(status: .denied))
        await start()
        #expect(store.savedSubscriptionIDs.isEmpty)
        store.stopFailingSubscriptionSaves()

        await rig.follow.resume()
        await registration?.saving?.value

        #expect(store.savedSubscriptionIDs == ["alert-created"])
    }

    @Test func aSlowSubscriptionDoesNotHoldBackStart() async {
        let gate = Gate()
        store.holdSubscriptionSaves(at: gate)
        connect(FakeNotificationCenter(status: .denied))

        #expect(await rig.start("claude") == .started)

        #expect(rig.client.running.count == 1)
        await gate.open()
        await registration?.saving?.value
    }

    @Test(arguments: [UNAuthorizationStatus.denied, .notDetermined])
    func notFollowingDoesNotRegister(_ status: UNAuthorizationStatus) async {
        let center = FakeNotificationCenter(status: status)
        await relaunch(center)
        await rig.follow.stop()

        #expect(registered.count == 0)
        #expect(unregistered.count == 0)
        #expect(center.events.isEmpty)
    }

    @Test func aFailedStartDoesNotRegister() async {
        rig.client.refuse(true)
        connect(FakeNotificationCenter(status: .denied))
        #expect(await rig.start("claude") == .failed)
        #expect(registered.count == 0)
    }

    @Test func stopWithoutPermissionUnregistersAndKeepsTheSubscription() async {
        connect(FakeNotificationCenter(status: .denied))
        await start()

        await rig.follow.stop()

        #expect(unregistered.count == 1)
        #expect(store.savedSubscriptionIDs == ["alert-created"])
        await rig.follow.resume()
        #expect(unregistered.count == 1)
    }

    @Test func stopWithPermissionStaysRegistered() async {
        connect(FakeNotificationCenter(status: .authorized))
        await start()
        await rig.follow.stop()
        #expect(unregistered.count == 0)
    }

    @Test func permissionIsReadWhenFollowingEnds() async {
        let center = FakeNotificationCenter(status: .denied)
        connect(center)
        await start()
        center.set(.authorized)
        await rig.follow.stop()
        #expect(unregistered.count == 0)

        let permission = connect(center)
        await permission.refresh()
        await start()
        center.set(.denied)
        await rig.follow.stop()
        #expect(unregistered.count == 1)
        #expect(permission.state == .granted)
    }

    @Test func startingAgainWhilePermissionIsReadStaysRegistered() async {
        let center = FakeNotificationCenter(status: .denied)
        connect(center)
        await start()
        let gate = Gate()
        center.holdNextStatus(at: gate)
        let stop = Task { await rig.follow.stop() }
        await gate.waitUntilReached()

        await start()
        await gate.open()
        await stop.value

        #expect(unregistered.count == 0)
        #expect(registered.count == 2)
    }

    @Test func startingAgainDuringASlowSubscriptionRegistersAgain() async {
        let gate = Gate()
        store.holdSubscriptionSaves(at: gate)
        connect(FakeNotificationCenter(status: .denied))
        #expect(await rig.start("claude") == .started)
        await gate.waitUntilReached()
        await rig.follow.stop()
        #expect(unregistered.count == 1)

        #expect(await rig.start("claude") == .started)
        await gate.open()
        await registration?.saving?.value

        #expect(registered.count == 2)
        #expect(store.subscriptionSaveAttempts == 1)
    }

    enum Ending: CaseIterable { case signedOut, noRecord, anotherAccount, dismissed, liveActivitiesOff, dataDeleted }

    @Test(arguments: Ending.allCases)
    func everyEndUnregisters(_ ending: Ending) async throws {
        connect(FakeNotificationCenter(status: .denied))
        await start()

        switch ending {
        case .signedOut:
            rig.cloud.failFetches(with: CKError(.notAuthenticated))
            await rig.repository.refresh()
        case .noRecord:
            try await rig.cloud.delete(recordNames: [CloudRecords.Snapshot.recordName])
            await rig.repository.refresh()
        case .anotherAccount:
            rig.account.signIn("B")
            await rig.follow.checkAccount()
        case .dismissed:
            rig.client.dismissAll()
            await rig.repository.refresh()
        case .liveActivitiesOff:
            rig.client.dismissAll()
            rig.client.allow(false)
            await rig.follow.resume()
        case .dataDeleted:
            let deletion = try DeletionRig()
            deletion.app.deletion.stopFollowing = { [rig] in await rig.follow.forget() }
            await deletion.app.deletion.confirmAndRun()
            #expect(deletion.app.deletion.state == .deleted)
        }

        #expect(unregistered.count == 1)
        #expect(store.savedSubscriptionIDs == ["alert-created"])
    }

    @Test func anEndWhileTheAppWasClosedUnregistersAtLaunch() async {
        let center = FakeNotificationCenter(status: .denied)
        connect(center)
        await start()
        rig.client.dismissAll()

        await relaunch(center)

        #expect(rig.follow.status == .stoppedBySystem)
        #expect(registered.count == 1)
        #expect(unregistered.count == 1)
    }

    @Test func stopFromTheActivityWithoutTheAppUnregistersAtLaunch() async {
        let center = FakeNotificationCenter(status: .denied)
        connect(center)
        await start()
        StopFollowingIntent.clearChoice(isSample: false, in: rig.defaults)
        rig.client.dismissAll()

        await relaunch(center)

        #expect(unregistered.count == 1)
    }

    @Test func aStartBeforeTheFirstCheckKeepsTheRegistration() async {
        let center = FakeNotificationCenter(status: .denied)
        connect(center)
        await start()
        rig.relaunch()
        connect(center)
        rig.cloud.failFetches(with: CKError(.networkUnavailable))
        rig.account.signIn(nil)

        #expect(await rig.start("codex") == .noReading)

        #expect(unregistered.count == 0)
    }

    @Test func theDisabledFeatureNeverRegisters() async {
        let center = FakeNotificationCenter(status: .denied)
        connect(center)
        await start()

        await relaunch(center, isEnabled: false)
        #expect(await rig.start("claude") == .failed)
        await rig.repository.refresh()

        #expect(registered.count == 1)
        #expect(unregistered.count == 0)
        #expect(center.events.isEmpty)
    }

    @Test func aSampleNeverRegisters() async throws {
        connect(FakeNotificationCenter(status: .denied))
        let mode = rig.mode()
        mode.start()
        #expect(await mode.startFollowing(FollowChoice(["codex"])) == .started)
        await mode.resumeFollowing()
        mode.stop()
        await mode.leaving?.value

        #expect(registered.count == 0)
        #expect(unregistered.count == 0)
        #expect(mode.sampleFollow.onFollowing == nil)
    }
}
