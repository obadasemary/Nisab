import Foundation
import NisabCore
import SwiftData
import Testing
@testable import Nisab

@Suite @MainActor
struct DemoModeTests {
    private let now = Date(timeIntervalSince1970: 1_798_000_000)

    @Test(.comparesWithEnglish) func startPublishesSeededRepositoriesAndStopRestoresLiveObjects() throws {
        let fixture = try Fixture(now: now)
        let mode = fixture.mode
        #expect(!mode.isOn)
        #expect(mode.activeSession.repository.snapshot == nil)

        mode.start()

        let sample = try #require(mode.session)
        let providers: Set<String> = ["codex", "claude", "cursor"]
        let storesAreInMemory = sample.container.configurations.allSatisfy(\.isStoredInMemoryOnly)
        #expect(storesAreInMemory)
        #expect(sample.container !== fixture.live.container)
        #expect(sample.repository.snapshot?.macName == "Sample Mac")
        #expect(sample.repository.state == .loaded)
        #expect(sample.repository.heartbeat?.macName == "Sample Mac")
        #expect(Set(sample.costs.histories.keys) == providers)
        #expect(Set(sample.history.points.keys) == providers)
        #expect(!sample.alerts.days.isEmpty)
        #expect(sample.alerts.canEdit)

        mode.stop()

        let restored = mode.activeSession
        #expect(!mode.isOn)
        #expect(restored.container === fixture.live.container)
        #expect(restored.repository === fixture.live.repository)
        #expect(restored.costs === fixture.live.costs)
        #expect(restored.history === fixture.live.history)
        #expect(restored.alerts === fixture.live.alerts)
        #expect(restored.budget === fixture.live.budget)
        #expect(restored.permission === fixture.live.permission)
        #expect(restored.remote === fixture.live.remote)
        #expect(restored.repository.snapshot == nil)
    }

    @Test func editsAreInMemoryAndStartingAgainGivesFreshSettings() async throws {
        let fixture = try Fixture(now: now)
        fixture.live.budget.monthlyBudget = 900
        defer { fixture.live.budget.monthlyBudget = nil }
        let mode = fixture.mode
        let liveThresholds = fixture.live.alerts.settings
        let domains = [UserDefaults.standard, try #require(UserDefaults(suiteName: NisabApp.appGroup)), fixture.defaults]
        let persistedBudgets = domains.map { $0.object(forKey: BudgetStore.key) as? Double }
        let persistedThresholds = domains.map { $0.data(forKey: AlertSettingsMirror.key) }

        mode.start()
        let sample = try #require(mode.session)
        let originalBudget = sample.budget.monthlyBudget
        let originalSettings = sample.alerts.settings
        sample.budget.monthlyBudget = 25
        sample.alerts.update { $0.sessionThresholds = [70] }
        await sample.alerts.flushPendingSave()
        await sample.alerts.refresh()
        #expect(sample.budget.monthlyBudget == 25)
        #expect(sample.alerts.settings.sessionThresholds == [70])
        #expect(domains.map { $0.object(forKey: BudgetStore.key) as? Double } == persistedBudgets)
        #expect(domains.map { $0.data(forKey: AlertSettingsMirror.key) } == persistedThresholds)
        #expect(fixture.live.budget.monthlyBudget == 900)
        #expect(fixture.live.alerts.settings == liveThresholds)

        let relaunched = DemoMode(live: fixture.live, router: AppRouter(), now: { now })
        #expect(!relaunched.isOn)
        #expect(relaunched.activeSession.budget.monthlyBudget == 900)

        mode.stop()
        mode.start()
        let next = try #require(mode.session)
        #expect(next.budget.monthlyBudget == originalBudget)
        #expect(next.alerts.settings == originalSettings)
        #expect(next.container !== sample.container)
    }

    @Test(arguments: [660.0, 10_800.0])
    func sampleRemainsFresh(seconds: TimeInterval) throws {
        let fixture = try Fixture(now: now)
        fixture.mode.start()
        let sample = try #require(fixture.mode.session)
        let displayDate = fixture.mode.displayDate(at: now.addingTimeInterval(seconds))
        #expect(!sample.repository.isStale)
        #expect(sample.repository.snapshot?.generatedAt == now.addingTimeInterval(-60))
        #expect(sample.repository.staleMessage == nil)
        #expect(sample.costs.namedStaleMessage(order: ["codex"], now: displayDate) == nil)
        #expect(sample.costs.staleMessage(order: ["codex"], now: displayDate) == nil)
        #expect(displayDate == now)
    }

    @Test(.comparesWithEnglish) func sampleAccountStatusSkipsAccountLookup() async throws {
        let fixture = try Fixture(now: now)
        fixture.mode.start()
        let lookup = CallCounter()
        let sample = try #require(fixture.mode.session)

        #expect(sample.accountStatus.initialText == "Sample data")
        let sampleText = await sample.accountStatus.text {
            lookup.count += 1
            return "Signed in"
        }
        #expect(sampleText == "Sample data")
        #expect(lookup.count == 0)

        fixture.mode.stop()
        let liveText = await fixture.mode.activeSession.accountStatus.text {
            lookup.count += 1
            return "Signed in"
        }
        #expect(liveText == "Signed in")
        #expect(lookup.count == 1)
    }

    @Test(.comparesWithEnglish) func clearingSampleCacheLeavesLiveCacheIntact() async throws {
        let fixture = try Fixture(now: now, hasLiveSnapshot: true)
        fixture.mode.start()
        let sample = try #require(fixture.mode.session)

        await sample.clearCache()

        #expect(sample.repository.snapshot?.macName == "Sample Mac")
        #expect(sample.costs.histories.count == 3)
        #expect(sample.history.points.count == 3)
        #expect(!sample.alerts.days.isEmpty)
        #expect(fixture.live.repository.snapshot?.macName == "Live Mac")
        #expect(try fixture.live.container.mainContext.fetchCount(FetchDescriptor<CachedSnapshot>()) == 1)
    }

    @Test func switchingClearsProviderPathsAndKeepsTabSelection() throws {
        let fixture = try Fixture(now: now)
        let router = fixture.router
        router.selection = .settings
        router.limitsPath = ["codex"]
        router.alertsPath = ["cursor"]

        fixture.mode.start()

        #expect(router.selection == .settings)
        #expect(router.limitsPath.isEmpty)
        #expect(router.alertsPath.isEmpty)
        router.selection = .limits
        router.limitsPath = ["claude"]
        router.alertsPath = ["codex"]

        fixture.mode.stop()

        #expect(router.selection == .limits)
        #expect(router.limitsPath.isEmpty)
        #expect(router.alertsPath.isEmpty)
    }

    @Test func openingRealNotificationRoutesToLiveProvider() throws {
        let fixture = try Fixture(now: now)
        let delegate = AppDelegate()
        delegate.onOpenProvider = fixture.mode.openNotification
        fixture.mode.start()
        fixture.router.limitsPath = ["codex"]

        delegate.open("claude")

        #expect(!fixture.mode.isOn)
        #expect(fixture.mode.activeSession.repository === fixture.live.repository)
        #expect(fixture.router.selection == .alerts)
        #expect(fixture.router.alertsPath == ["claude"])
        #expect(fixture.router.limitsPath.isEmpty)
    }

    @Test func samplePermissionDoesNotQueryOrRegisterWithTheSystem() async throws {
        let fixture = try Fixture(now: now)
        fixture.mode.start()
        let sample = try #require(fixture.mode.session)

        await sample.permission.refresh()
        await sample.permission.requestIfNeeded()

        #expect(sample.permission.state == .unknown)
        #expect(fixture.notificationCenter.events.isEmpty)
        #expect(fixture.registrations.count == 0)
    }

    @Test func sampleCardsDoNotCompleteSetup() throws {
        let fixture = try Fixture(now: now)
        let progress = SetupProgress(defaults: fixture.defaults)
        #expect(fixture.mode.limitsScreen(setupProgress: progress) == .checklist(PhoneSetup(heartbeat: nil, snapshot: nil)))

        fixture.mode.start()
        let sample = try #require(fixture.mode.session?.repository.snapshot)
        progress.recordCompletion(if: fixture.mode.hasLiveSetupEvidence)

        #expect(fixture.router.selection == .limits)
        #expect(fixture.mode.limitsScreen(setupProgress: progress) == .cards(sample))
        #expect(!progress.setupCompleted)
        #expect(fixture.defaults.object(forKey: "setupCompleted") == nil)

        fixture.mode.stop()

        #expect(fixture.mode.limitsScreen(setupProgress: progress) == .checklist(PhoneSetup(heartbeat: nil, snapshot: nil)))
    }

    @MainActor
    private struct Fixture {
        let defaults: UserDefaults
        let live: AppSession
        let mode: DemoMode
        let router = AppRouter()
        let notificationCenter = FakeNotificationCenter(status: .authorized)
        let registrations = CallCounter()

        init(now: Date, hasLiveSnapshot: Bool = false) throws {
            let name = "DemoModeTests-\(UUID())"
            let defaults = try #require(UserDefaults(suiteName: name))
            self.defaults = defaults
            let configuration = ModelConfiguration(schema: NisabApp.schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
            let container = try ModelContainer(for: NisabApp.schema, configurations: configuration)
            let context = container.mainContext
            if hasLiveSnapshot {
                let reading = DemoData(now: now).snapshot
                let liveSnapshot = try UsageSnapshot(
                    generatedAt: now, cliVersion: reading.cliVersion, macName: "Live Mac", usageJSON: reading.usageJSON
                )
                context.insert(CachedSnapshot(liveSnapshot))
                try context.save()
            }
            let store = FakeCloudStore()
            let registrations = registrations
            let repository = SnapshotRepository(store: store, context: context)
            live = AppSession(
                container: container,
                repository: repository,
                costs: CostRepository(store: store, context: context),
                history: HistoryRepository(store: store, context: context),
                alerts: AlertsRepository(store: FakeAlertStore(), context: context, defaults: defaults),
                budget: BudgetStore(defaults: defaults),
                permission: NotificationPermission(client: notificationCenter) {
                    registrations.count += 1
                    return true
                },
                remote: RemoteRepository(store: FakeRemoteStore(), snapshots: repository, defaults: defaults),
                follow: .sample(client: FakeActivityClient()),
                sampleDate: nil
            )
            mode = DemoMode(live: live, router: router, now: { now })
        }
    }
}
