import Foundation
import NisabCore
import SwiftData
import Testing
import UIKit
@testable import Nisab

@MainActor
@Suite(.serialized)
final class LaunchBeforeUnlockTests {
    private let rig: ReturnRig
    private let delegate = AppDelegate()
    private let reminders = FakeFallbackCenter()
    private let previousStop = StopFollowingIntent.stop
    private var isUnlocked = false
    private var opened = 0

    init() throws {
        rig = try ReturnRig()
        delegate.settingsDefaults = rig.rig.defaults
        delegate.scheduler = ResetFallbackScheduler(center: reminders, defaults: rig.rig.defaults)
    }

    isolated deinit {
        StopFollowingIntent.stop = previousStop
    }

    private func makeLaunch() -> AppLaunch {
        AppLaunch(canOpen: { self.isUnlocked }, client: rig.rig.client, make: {
            self.opened += 1
            return OpenedApp(
                demoMode: self.rig.mode, setupProgress: SetupProgress(defaults: self.rig.rig.defaults),
                costPreferences: CostPreferences(defaults: self.rig.rig.defaults)
            )
        })
    }

    @Test func nothingIsBuiltBeforeTheFirstUnlock() {
        let launch = makeLaunch()

        launch.finish(delegate)

        #expect(launch.app == nil)
        #expect(opened == 0)
        #expect(delegate.onAlertReceived == nil)
    }

    @Test(arguments: [
        UIApplication.protectedDataDidBecomeAvailableNotification, UIApplication.willEnterForegroundNotification,
        UIApplication.didBecomeActiveNotification,
    ])
    func theUnlockOpensTheAppOnceWithoutARelaunch(_ name: Notification.Name) {
        let center = NotificationCenter()
        let launch = makeLaunch()
        launch.finish(delegate, center: center)
        center.post(name: name, object: nil)
        #expect(launch.app == nil)

        isUnlocked = true
        center.post(name: name, object: nil)
        center.post(name: name, object: nil)

        #expect(launch.app != nil)
        #expect(opened == 1)
        #expect(delegate.onAlertReceived != nil)
    }

    @Test func anUnlockedLaunchOpensAtOnce() {
        isUnlocked = true
        let launch = makeLaunch()

        launch.finish(delegate)

        #expect(launch.app != nil)
        #expect(opened == 1)
    }

    @Test func aPushBeforeTheUnlockChangesNothing() async {
        let before = rig.rig.defaults.dictionaryRepresentation() as NSDictionary
        let launch = makeLaunch()
        launch.finish(delegate, center: NotificationCenter())

        let result = await AppDelegateBackgroundTests.deliver(AppDelegateBackgroundTests.thresholdPayload(), to: delegate)

        #expect(launch.app == nil)
        #expect(result == .noData)
        #expect(opened == 0)
        #expect(await reminders.added.isEmpty)
        #expect(rig.rig.defaults.dictionaryRepresentation() as NSDictionary == before)
    }

    @Test func aPushAfterTheUnlockOpensTheApp() async {
        let launch = makeLaunch()
        launch.finish(delegate, center: NotificationCenter())
        isUnlocked = true

        await delegate.receive(Self.push("alert-new"))

        #expect(launch.app != nil)
        #expect(opened == 1)
    }

    @Test func aHeldPushIsDeliveredOnce() async {
        delegate.isOpen = { false }
        await delegate.receive(Self.push("alert-held"))
        delegate.isOpen = { true }
        let (received, continuation) = AsyncStream.makeStream(of: AlertPush.self)
        var iterator = received.makeAsyncIterator()

        delegate.onAlertPush = { continuation.yield($0) }
        #expect(await iterator.next()?.recordName == "alert-held")
        delegate.onAlertPush = { continuation.yield($0) }
        await delegate.receive(Self.push("alert-next"))

        #expect(await iterator.next()?.recordName == "alert-next")
    }

    @Test func stopTappedBeforeTheUnlockIsDoneAfterIt() async throws {
        try await rig.follow("claude")
        #expect(rig.rig.follow.isFollowed)
        let launch = makeLaunch()
        launch.finish(delegate, center: NotificationCenter())

        await StopFollowingIntent.stop?(false)
        #expect(rig.rig.follow.isFollowed)

        isUnlocked = true
        launch.open()
        await launch.heldStops?.value

        #expect(!rig.rig.follow.isFollowed)
    }

    @Test func stopTappedBeforeTheUnlockRemovesTheCardEvenWhenIOSEndsNisabFirst() async throws {
        try await rig.follow("claude")
        let launch = makeLaunch()
        launch.finish(delegate, center: NotificationCenter())

        await StopFollowingIntent.stop?(false)
        #expect(launch.app == nil)
        #expect(rig.rig.client.running.isEmpty)

        rig.relaunch()
        await rig.mode.appBecameActive()
        #expect(rig.rig.client.started.count == 1)
        #expect(rig.rig.client.running.isEmpty)
    }

    @Test func aLiveCardSurvivesALaunchBeforeTheUnlock() async throws {
        try await rig.follow("claude")
        let cards = await rig.rig.client.follows().count
        #expect(cards == 1)
        rig.relaunch()
        let launch = makeLaunch()

        launch.finish(delegate, center: NotificationCenter())
        await delegate.receive(Self.push("alert-early"))
        #expect(await rig.rig.client.follows().count == cards)

        isUnlocked = true
        launch.open()
        await rig.mode.resumeFollowing()

        #expect(await rig.rig.client.follows().count == cards)
        #expect(rig.rig.follow.isFollowed)
    }

    private static func push(_ recordName: String) -> AlertPush {
        AlertPush(recordName: recordName, provider: "claude", kind: .sessionReset, windowResetsAt: nil, threshold: nil, firedAt: nil)
    }
}

extension LaunchBeforeUnlockTests {
    private func launchLocked(after age: TimeInterval) async throws -> (launch: AppLaunch, center: NotificationCenter) {
        let week = ReturnRig.Usage(week: 40)
        try await rig.follow("claude", "codex", usages: ["claude": week, "codex": week])
        rig.rig.advance(age)
        if age >= FollowListing.lifetime { rig.rig.client.endAll() }
        rig.relaunch()
        rig.rig.place.isInBackground = true
        rig.isActive = false
        delegate.scheduler = ResetFallbackScheduler(center: reminders, defaults: rig.rig.defaults, now: { [rig] in MainActor.assumeIsolated { rig.rig.now } })
        let center = NotificationCenter()
        let launch = makeLaunch()
        launch.finish(delegate, center: center)
        return (launch, center)
    }

    private func open() async {
        rig.rig.place.isInBackground = false
        rig.isActive = true
        await rig.mode.appBecameActive()
    }

    @Test(arguments: [5_400, 32_400] as [TimeInterval])
    func aRenewalThatIsDueWaitsForTheUnlockAndForNisabToOpen(_ age: TimeInterval) async throws {
        let (launch, center) = try await launchLocked(after: age)
        let client = rig.rig.client
        let hasEnded = age >= FollowListing.lifetime
        let before = rig.rig.defaults.dictionaryRepresentation() as NSDictionary
        let (added, lookups) = (rig.center.added.count, client.lookups)

        await delegate.receive(Self.push("alert-early"))
        center.post(name: UIApplication.protectedDataDidBecomeAvailableNotification, object: nil)
        #expect(launch.app == nil)
        #expect(client.lookups == lookups)
        #expect(client.started.count == 1)
        #expect(client.removed.isEmpty)
        #expect(rig.rig.defaults.dictionaryRepresentation() as NSDictionary == before)

        isUnlocked = true
        center.post(name: UIApplication.protectedDataDidBecomeAvailableNotification, object: nil)
        await rig.mode.resumeFollowing()
        #expect(launch.app != nil)
        #expect(client.started.count == 1)
        #expect(client.running.count == (hasEnded ? 0 : 1))
        #expect(rig.rig.follow.isFollowed || hasEnded)

        await open()
        await open()

        let card = try #require(client.running.first)
        #expect(client.running.count == 1)
        #expect(client.started.count == 2)
        #expect(card.state.providers == ["claude", "codex"])
        #expect(FollowModel(card.state, isStale: false, locale: FollowSamples.english).rows.map { $0.week?.percent } == ["40%", "40%"])
        #expect(rig.center.added.count == added)
        #expect(client.scheduled.count == 2)
    }

    @Test func stopBeforeTheUnlockWinsOverARenewalThatIsDue() async throws {
        let (launch, center) = try await launchLocked(after: 5_400)
        await StopFollowingIntent.stop?(false)
        #expect(rig.rig.follow.isFollowed)

        isUnlocked = true
        center.post(name: UIApplication.didBecomeActiveNotification, object: nil)
        await open()
        await launch.heldStops?.value
        await open()

        #expect(rig.rig.client.started.count == 1)
        #expect(rig.rig.client.running.isEmpty)
        #expect(rig.rig.follow.status == .off)
        #expect(rig.center.pending.isEmpty)
        #expect(rig.rig.client.returns.isEmpty)
        #expect(rig.rig.defaults.object(forKey: FollowStorage.choiceKey) == nil)
    }

    @Test func stopBeforeTheUnlockIsFinalEvenWhenIOSEndsNisabFirst() async throws {
        let (launch, _) = try await launchLocked(after: 5_400)
        await StopFollowingIntent.stop?(false)
        #expect(launch.app == nil)
        #expect(rig.rig.client.running.isEmpty)
        rig.relaunch()

        await rig.mode.resumeFollowing()
        await open()

        #expect(rig.rig.client.started.count == 1)
        #expect(rig.rig.client.running.isEmpty)
    }

    @Test func aReturnThatPassedBeforeTheUnlockIsNotAnnouncedAgain() async throws {
        let (launch, center) = try await launchLocked(after: 7_260)
        rig.center.deliver("claude")
        rig.center.deliver("codex")
        let (added, scheduled) = (rig.center.added.count, rig.rig.client.scheduled.count)
        #expect(!rig.macAlertHasSound())
        _ = await AppDelegateBackgroundTests.deliver(ReturnRig.resetPayload(), to: delegate)

        isUnlocked = true
        center.post(name: UIApplication.protectedDataDidBecomeAvailableNotification, object: nil)
        await rig.mode.resumeFollowing()
        await open()
        await rig.returns?.plan()

        #expect(launch.app != nil)
        #expect(rig.rig.client.running.map(\.id) == ["new-2"])
        #expect(rig.center.added.count == added)
        #expect(rig.rig.client.scheduled.count == scheduled)
        #expect(rig.center.pending.isEmpty)
        #expect(await reminders.added.isEmpty)
        #expect(!rig.macAlertHasSound())
    }
}

@MainActor
final class LocalStoreTests {
    private let folder = FileManager.default.temporaryDirectory.appending(path: "LocalStore-\(UUID())")
    private var url: URL { folder.appending(path: "Nisab.store") }

    init() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: folder)
    }

    private func setPermissions(_ permissions: Int) throws {
        for file in try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) {
            try FileManager.default.setAttributes([.posixPermissions: permissions], ofItemAtPath: file.path)
        }
    }

    @Test func anUnreadableStoreWaitsOnlyWhileProtectedDataIsUnavailable() throws {
        try Data("store".utf8).write(to: url)
        #expect(LocalStore.canOpen(url, isProtectedDataAvailable: false))

        try setPermissions(0)

        #expect(!LocalStore.canOpen(url, isProtectedDataAvailable: false))
        #expect(LocalStore.canOpen(url, isProtectedDataAvailable: true))
    }

    @Test func aMissingStoreIsCreatedOnlyOnAnUnlockedPhone() {
        #expect(!LocalStore.canOpen(url, isProtectedDataAvailable: false))
        #expect(LocalStore.canOpen(url, isProtectedDataAvailable: true))
        #expect(LocalStore.canOpen(nil, isProtectedDataAvailable: false))
    }

    @Test func aCorruptStoreStillReachesTheFailure() throws {
        let garbage = Data(repeating: 0x41, count: 8_192)
        try garbage.write(to: url)

        #expect(LocalStore.canOpen(url, isProtectedDataAvailable: false))
        #expect(throws: (any Error).self) { try LocalStore.open(at: url) }
    }

    @Test func anUnreadableStoreFailsToOpenAndKeepsItsData() throws {
        do {
            let container = try LocalStore.open(at: url)
            container.mainContext.insert(CachedAlertSettings(.defaults, isDirty: false))
            try container.mainContext.save()
        }
        try setPermissions(0)
        #expect(throws: (any Error).self) { try LocalStore.open(at: url) }
        try setPermissions(0o600)

        let container = try LocalStore.open(at: url)

        #expect(try container.mainContext.fetch(FetchDescriptor<CachedAlertSettings>()).count == 1)
    }
}
