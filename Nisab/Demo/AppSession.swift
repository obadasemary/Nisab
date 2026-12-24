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
    let sampleDate: Date?

    var accountStatus: SettingsAccountStatus {
        sampleDate == nil ? .live : .sample
    }

    static func live(container: ModelContainer, defaults: UserDefaults) -> Self {
        let context = container.mainContext
        let alertStore = CloudKitAlertStore()
        let registrar = PushRegistrar(store: alertStore) { UIApplication.shared.registerForRemoteNotifications() }
        return Self(
            container: container,
            repository: SnapshotRepository(
                store: CloudKitStore(), context: context, widgetPublisher: WidgetData.file.map { WidgetSnapshotPublisher(store: $0) }
            ),
            costs: CostRepository(store: CloudKitStore(), context: context),
            history: HistoryRepository(store: CloudKitStore(), context: context),
            alerts: AlertsRepository(store: alertStore, context: context, defaults: defaults),
            budget: BudgetStore(defaults: defaults),
            permission: NotificationPermission(client: SystemNotificationCenter()) { await registrar.register() },
            sampleDate: nil
        )
    }

    static func demo(now: Date) throws -> Self {
        let configuration = ModelConfiguration(schema: NisabApp.schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: NisabApp.schema, configurations: configuration)
        let context = container.mainContext
        let data = DemoData(now: now.addingTimeInterval(-60))
        try seed(data, in: context)
        let cloud = DemoCloudStore(data: data)
        return Self(
            container: container,
            repository: SnapshotRepository(store: cloud, context: context, now: { now }),
            costs: CostRepository(store: cloud, context: context, now: { now }),
            history: HistoryRepository(store: cloud, context: context, now: { now }),
            alerts: AlertsRepository(store: DemoAlertStore(data: data), context: context, defaults: nil, now: { now }),
            budget: BudgetStore(monthlyBudget: 150),
            permission: NotificationPermission(),
            sampleDate: now
        )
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
