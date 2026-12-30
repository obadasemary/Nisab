import Foundation
import NisabCore
import SwiftData
import UIKit

@MainActor
struct AppSession {
    let container: ModelContainer
    let repository: SnapshotRepository
    let costs: CostRepository
    let history: HistoryRepository
    let alerts: AlertsRepository
    let budget: BudgetStore
    let permission: NotificationPermission
    let remote: RemoteRepository
    let follow: FollowController
    let sampleDate: Date?
    var deletion: CloudDataDeletion?
    var followRefresh: FollowRefresh?
    var returns: ReturnScheduler?
    var registrar: PushRegistrar?

    var accountStatus: SettingsAccountStatus {
        sampleDate == nil ? .live : .sample
    }

    static func live(container: ModelContainer, defaults: UserDefaults) -> Self {
        let context = container.mainContext
        let deletions = DeletionLog(defaults: defaults) {
            try await firstAnswer(within: .seconds(15)) { try await CloudKitEraseStore.currentUser() }
        }
        let alertStore = CloudKitAlertStore()
        let registrar = PushRegistrar(
            store: alertStore, account: { try await deletions.currentAccount() },
            registerForRemoteNotifications: { UIApplication.shared.registerForRemoteNotifications() },
            unregisterForRemoteNotifications: { UIApplication.shared.unregisterForRemoteNotifications() }
        )
        let permission = NotificationPermission(client: SystemNotificationCenter()) { await registrar.register() }
        let repository = SnapshotRepository(
            store: CloudKitStore(), context: context, widgetPublisher: WidgetData.file.map { WidgetSnapshotPublisher(store: $0) },
            isSignedOut: { await CloudKitStore.isSignedOut() }
        )
        let costs = CostRepository(store: CloudKitStore(), context: context)
        let history = HistoryRepository(store: CloudKitStore(), context: context)
        let alerts = AlertsRepository(store: alertStore, context: context, defaults: defaults, deletions: deletions)
        let remote = RemoteRepository(store: CloudKitRemoteStore(), snapshots: repository, defaults: defaults, deletions: deletions)
        let follow = FollowController(client: SystemActivityClient(), store: FollowStore(defaults: defaults), isSample: false) {
            try await deletions.currentAccount()
        }
        follow.connect(to: repository)
        FollowRegistration(registrar: registrar, permission: permission, defaults: defaults).connect(to: follow)
        let followRefresh = FollowRefresh(scheduler: SystemRefreshScheduler(), follow: follow, defaults: defaults)
        followRefresh.connect()
        let deletion = CloudDataDeletion(
            store: { CloudKitEraseStore(owner: $0) }, log: deletions, snapshots: repository, costs: costs, history: history,
            alerts: alerts, remote: remote
        )
        deletion.stopFollowing = { await follow.forget() }
        var session = Self(
            container: container,
            repository: repository,
            costs: costs,
            history: history,
            alerts: alerts,
            budget: BudgetStore(defaults: defaults),
            permission: permission,
            remote: remote,
            follow: follow,
            sampleDate: nil,
            deletion: deletion,
            followRefresh: followRefresh,
            registrar: registrar
        )
        if ReturnPreview.seconds().isEmpty {
            let returns = ReturnScheduler(center: SystemReturnCenter(), activities: SystemActivityClient(), session: session, defaults: defaults)
            returns.connect()
            session.returns = returns
        }
        return session
    }

    static func demo(now: Date, follow: FollowController? = nil) throws -> Self {
        let configuration = ModelConfiguration(schema: NisabApp.schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: NisabApp.schema, configurations: configuration)
        let context = container.mainContext
        let data = DemoData(now: now.addingTimeInterval(-60))
        try seed(data, in: context)
        let cloud = DemoCloudStore(data: data)
        let repository = SnapshotRepository(store: cloud, context: context, now: { now })
        return Self(
            container: container,
            repository: repository,
            costs: CostRepository(store: cloud, context: context, now: { now }),
            history: HistoryRepository(store: cloud, context: context, now: { now }),
            alerts: AlertsRepository(store: DemoAlertStore(data: data), context: context, defaults: nil, now: { now }),
            budget: BudgetStore(monthlyBudget: 150),
            permission: NotificationPermission(),
            remote: RemoteRepository(store: nil, snapshots: repository, defaults: nil),
            follow: follow ?? .sample(client: SystemActivityClient()),
            sampleDate: now
        )
    }

    func accountChanged() async {
        registrar?.accountChanged()
        await permission.refresh()
    }

    func clearCache() async {
        history.clearCache()
        await repository.clearCache()
        costs.clearCache()
        await costs.refresh(providers: repository.snapshot?.providers.map(\.provider) ?? [], force: true)
        await alerts.clearHistoryCache()
        await history.refresh(usages: repository.snapshot?.providers ?? [], force: true)
    }

    private static func seed(_ data: DemoData, in context: ModelContext) throws {
        context.insert(CachedSnapshot(data.snapshot))
        context.insert(CachedHeartbeat(data.heartbeat))
        for cost in data.costs {
            context.insert(try CachedCostHistory(cost))
        }
        for (provider, points) in Dictionary(grouping: data.history, by: \.provider) {
            let coveredFrom = points.map(\.capturedAt).min() ?? data.snapshot.generatedAt
            context.insert(try CachedHistory(provider: provider, coveredFrom: coveredFrom, points: points))
        }
        for alert in data.alerts {
            context.insert(CachedAlert(alert))
        }
        context.insert(CachedAlertSettings(data.settings, isDirty: false))
        try context.save()
    }
}
