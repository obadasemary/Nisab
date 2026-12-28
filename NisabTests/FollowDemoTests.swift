import CloudKit
import Foundation
import NisabCore
import SwiftData
import SwiftUI
import Testing
@testable import Nisab

@MainActor @Suite(.serialized, .endsAHang)
struct FollowDemoTests {
    private let rig: FollowRig
    private let mode: DemoMode
    private let setupProgress: SetupProgress

    init() throws {
        rig = try FollowRig()
        mode = try Self.mode(rig)
        setupProgress = SetupProgress(defaults: rig.defaults)
    }

    private static func mode(_ rig: FollowRig, publisher: WidgetSnapshotPublisher? = nil) throws -> DemoMode {
        let context = rig.container.mainContext
        let repository = publisher.map { SnapshotRepository(store: rig.cloud, context: context, widgetPublisher: $0) } ?? rig.repository
        let live = AppSession(
            container: rig.container,
            repository: repository,
            costs: CostRepository(store: rig.cloud, context: context),
            history: HistoryRepository(store: rig.cloud, context: context),
            alerts: AlertsRepository(store: FakeAlertStore(), context: context, defaults: rig.defaults),
            budget: BudgetStore(defaults: rig.defaults),
            permission: NotificationPermission(),
            remote: RemoteRepository(store: FakeRemoteStore(), snapshots: rig.repository, defaults: rig.defaults),
            follow: rig.follow,
            sampleDate: nil
        )
        let sample = FollowController.sample(client: rig.client, isEnabled: rig.follow.isEnabled) { rig.now }
        return DemoMode(live: live, router: AppRouter(), sampleFollow: sample) { rig.now }
    }

    private func followForReal() async throws {
        try rig.publish(["claude": 20])
        #expect(await mode.startFollowing(FollowChoice(["claude"])) == .started)
    }

    @Test func demoShowsASecondActivityWithSampleReadings() async throws {
        try await followForReal()
        mode.start()

        #expect(await mode.startFollowing(FollowChoice(["codex", "claude", "cursor"])) == .started)

        #expect(rig.client.running.map(\.isSample) == [false, true])
        #expect(rig.client.started.last?.state.used == ["codex": 42, "claude": 67, "cursor": 83])
        #expect(rig.client.updates.isEmpty)
        #expect(mode.sampleFollow.status == .following)
    }

    @Test func demoStartedLateStillShowsAFreshReading() async throws {
        mode.start()
        rig.advance(3_600)

        #expect(await mode.startFollowing(FollowChoice(["codex"])) == .started)

        let state = try #require(rig.client.started.last?.state)
        #expect(state.phase(of: state.rows[0], isStale: false) == .current)
        #expect(state.rows[0].resetsAt.map { $0 > rig.now } == true)
    }

    @Test func demoStartSavesNothing() async throws {
        let account = rig.account.lookupCount
        let fetches = rig.cloud.fetchCount
        mode.start()

        #expect(await mode.startFollowing(FollowChoice(["codex"])) == .started)
        await mode.sampleFollow.resume()
        await mode.activeSession.repository.refresh()

        #expect(rig.defaults.dictionaryRepresentation().keys.filter { $0.hasPrefix("follow.") }.isEmpty)
        #expect(rig.follow.choice.providers.isEmpty)
        #expect(rig.follow.status == .off)
        #expect(rig.account.lookupCount == account)
        #expect(rig.cloud.fetchCount == fetches)
    }

    @Test func leavingDemoKeepsTheRealActivity() async throws {
        try await followForReal()
        mode.start()
        #expect(await mode.startFollowing(FollowChoice(["codex"])) == .started)

        mode.stop()
        await mode.leaving?.value

        #expect(rig.client.running.map(\.isSample) == [false])
        #expect(rig.follow.status == .following)
        #expect(mode.sampleFollow.status == .off)
    }

    @Test func stoppingTheRealActivityKeepsTheSample() async throws {
        try await followForReal()
        mode.start()
        #expect(await mode.startFollowing(FollowChoice(["codex"])) == .started)

        await mode.stopFollowing(isSample: false)
        #expect(rig.client.running.map(\.isSample) == [true])
        await mode.stopFollowing(isSample: true)
        #expect(rig.client.running.isEmpty)
    }

    @Test func alertDuringDemoUpdatesOnlyTheRealActivity() async throws {
        try await followForReal()
        mode.start()
        #expect(await mode.startFollowing(FollowChoice(["claude"])) == .started)
        rig.advance(300)
        try rig.publish(["claude": 82])
        let delegate = delegate()
        DelegateWiring(demoMode: mode, setupProgress: setupProgress).connect(delegate)

        await delegate.onAlertReceived?()

        #expect(rig.client.updates.map(\.used) == [["claude": 82]])
        #expect(rig.client.running.map(\.state.used) == [["claude": 82], ["claude": 67]])
    }

    @Test func aSampleLeftFromAnEarlierLaunchIsRemoved() async throws {
        try await followForReal()
        let state = try #require(rig.client.started.first?.state)
        rig.client.seed(RunningFollow(id: "sample", isSample: true, startedAt: rig.now, state: state, hasEnded: false))

        await mode.resumeFollowing()

        #expect(rig.client.running.map(\.isSample) == [false])
        #expect(rig.client.removed == ["sample"])
    }

    @Test func resumingDuringDemoKeepsTheSample() async throws {
        mode.start()
        #expect(await mode.startFollowing(FollowChoice(["codex"])) == .started)
        await mode.resumeFollowing()
        #expect(rig.client.running.map(\.isSample) == [true])
    }

    @Test func sampleTapStaysInDemo() async throws {
        mode.start()
        let session = try #require(mode.session)

        await mode.openWidget(try #require(WidgetLink.url(provider: "codex", isSample: true)))

        #expect(mode.isOn)
        #expect(mode.session?.repository === session.repository)
        #expect(mode.router.limitsPath == ["codex"])
    }

    @Test func sampleTapStartsDemo() async throws {
        try rig.publish(["claude": 20])
        await mode.openWidget(try #require(WidgetLink.url(provider: "codex", isSample: true)))

        #expect(mode.isOn)
        #expect(mode.router.selection == .limits)
        #expect(mode.router.limitsPath == ["codex"])
        #expect(rig.cloud.fetchCount == 0)
    }

    @Test func sampleTapWaitsForAWidgetWriteBeforeDemo() async throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID()).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let publisher = WidgetSnapshotPublisher(store: SnapshotFileStore(url: url), reload: {})
        let mode = try Self.mode(rig, publisher: publisher)
        publisher.save(try FollowRig.snapshot(["claude": 20], at: rig.now, resetsAt: rig.now + 60))

        await mode.openWidget(try #require(WidgetLink.url(provider: "codex", isSample: true)))
        while !mode.isOn { await Task.yield() }

        #expect(mode.router.limitsPath == ["codex"])
    }

    @Test func openingTheAppRefreshesWhatIsFollowed() async throws {
        await mode.appBecameActive()
        #expect(rig.cloud.fetchCount == 0)
        try await followForReal()
        rig.advance(300)
        try rig.publish(["claude": 82])

        await mode.appBecameActive()

        #expect(rig.client.updates.map(\.used) == [["claude": 82]])
    }

    @Test func sampleTapForAnUnknownProviderShowsTheList() async throws {
        await mode.openWidget(try #require(WidgetLink.url(provider: "unknown", isSample: true)))
        #expect(mode.isOn)
        #expect(mode.router.limitsPath.isEmpty)
    }

    @Test func realTapLeavesDemo() async throws {
        try await followForReal()
        mode.start()

        await mode.openWidget(try #require(WidgetLink.url(provider: "claude")))

        #expect(!mode.isOn)
        #expect(mode.router.limitsPath == ["claude"])
    }

    @Test func disabledFeatureIgnoresTheSampleLink() async throws {
        let rig = try FollowRig(isEnabled: false)
        let mode = try Self.mode(rig)
        await mode.openWidget(try #require(WidgetLink.url(provider: "codex", isSample: true)))
        #expect(!mode.isOn)
        mode.start()
        #expect(await mode.startFollowing(FollowChoice(["codex"])) == .failed)
        mode.stop()
        await mode.leaving?.value
        await mode.resumeFollowing()
        #expect(rig.client.lookups == 0)
    }

    @Test func stopWorksBeforeAnyWindow() async throws {
        try await followForReal()
        rig.relaunch()
        let relaunched = try Self.mode(rig)
        let previous = StopFollowingIntent.stop
        defer { StopFollowingIntent.stop = previous }

        FollowWiring(demoMode: relaunched).connect()
        _ = try await StopFollowingIntent(isSample: false).perform()

        #expect(rig.client.running.isEmpty)
        #expect(rig.client.removed == ["new-1"])
        #expect(rig.follow.status == .off)
        await relaunched.live.follow.resume()
        #expect(rig.follow.status == .off)
        #expect(rig.follow.choice.providers == ["claude"])
    }

    @Test func bothLaunchPathsUpdateTheActivityWithoutAWindow() async throws {
        try await followForReal()
        rig.relaunch()
        let relaunched = try Self.mode(rig)
        let previous = (StopFollowingIntent.stop, AppDelegate.onLaunch)
        defer { (StopFollowingIntent.stop, AppDelegate.onLaunch) = previous }
        rig.advance(300)
        try rig.publish(["claude": 82])

        FollowWiring(demoMode: relaunched).connect()
        AppDelegate.onLaunch = DelegateWiring(demoMode: relaunched, setupProgress: setupProgress).connect
        let delegate = delegate()
        AppDelegate.onLaunch?(delegate)
        await delegate.onAlertReceived?()

        #expect(rig.client.started.count == 1)
        #expect(rig.client.running.map(\.state.used) == [["claude": 82]])
        #expect(rig.follow.status == .following)
        _ = try await StopFollowingIntent(isSample: false).perform()
        #expect(rig.client.running.isEmpty)
    }

    private func delegate() -> AppDelegate {
        let delegate = AppDelegate()
        delegate.settingsDefaults = rig.defaults
        delegate.scheduler = ResetFallbackScheduler(center: FakeFallbackCenter())
        return delegate
    }

    @Test func releaseHidesTheButton() async throws {
        func size(_ follow: FollowController) -> CGSize {
            UIHostingController(rootView: FollowButton(follow: follow) {}).sizeThatFits(in: CGSize(width: 400, height: 400))
        }
        #expect(size(rig.follow).height > 20)
        #expect(size(try FollowRig(isEnabled: false).follow) == .zero)
    }

    @Test func sampleHasThreeProvidersAndFiveOnlyWhenAsked() {
        #expect(DemoData(now: rig.now).snapshot.providers.map(\.provider) == ["codex", "claude", "cursor"])
        let five = DemoData(now: rig.now, providers: DemoData.fiveProviders)
        #expect(five.snapshot.providers.map(\.provider) == ["codex", "claude", "cursor", "gemini", "antigravity"])
        #expect(five.snapshot.followReadings.count == 5)
        #expect(DemoData.shownProviders(arguments: ["Nisab"]) == ["codex", "claude", "cursor"])
    }
}
