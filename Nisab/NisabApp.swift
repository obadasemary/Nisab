import CloudKit
import NisabCore
import SwiftData
import SwiftUI

@main
struct NisabApp: App {
    static let appGroup = WidgetData.appGroup
    static let schema = Schema([
        CachedSnapshot.self, CachedHeartbeat.self, CachedCostHistory.self, CachedAlert.self, CachedAlertSettings.self,
        CachedHistory.self, CachedProviderReading.self,
    ])

    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase

    @State private var demoMode: DemoMode
    @State private var setupProgress: SetupProgress
    @State private var costPreferences: CostPreferences

    init() {
        SavedLanguageUpdate.run()
        let defaults = UserDefaults(suiteName: Self.appGroup) ?? .standard
        _costPreferences = State(initialValue: CostPreferences(defaults: defaults))
        let live = AppSession.live(container: Self.makeContainer(), defaults: defaults)
        _demoMode = State(initialValue: DemoMode(live: live, router: AppRouter()))
        _setupProgress = State(
            initialValue: SetupProgress(defaults: defaults, cachedSnapshot: live.repository.snapshot, cachedHistory: live.history.points)
        )
    }

    var body: some Scene {
        WindowGroup {
            let live = demoMode.live
            ZStack {
                tabs(session: demoMode.activeSession)
                    .id(demoMode.isOn)
            }
            .environment(demoMode)
            .environment(demoMode.router)
            .environment(setupProgress)
            .environment(costPreferences)
            .alert("Could not load sample data", isPresented: Bindable(demoMode).showsStartError) {
                Button("OK", role: .cancel) {}
            }
            .onAppear {
                connectDelegate()
            }
            .onOpenURL { url in
                Task { await demoMode.openWidget(url) }
            }
            .onChange(of: demoMode.hasLiveSetupEvidence, initial: true) { _, hasEvidence in
                setupProgress.recordCompletion(if: hasEvidence)
            }
            .task(id: reconcileKey) {
                await appDelegate.scheduler.reconcile(snapshot: live.repository.snapshot, alerts: live.alerts)
            }
            .task(id: scenePhase) {
                guard scenePhase == .active else { return }
                await live.deletion?.checkAccount()
                await live.alerts.refresh()
            }
            .task(id: registrationKey) {
                guard scenePhase == .active, !demoMode.isOn else { return }
                await live.remote.registerDevice(.current(now: .now))
            }
            .task(id: PermissionKey(isActive: scenePhase == .active, setupCompleted: setupProgress.setupCompleted && !demoMode.isOn)) {
                guard scenePhase == .active else { return }
                await live.permission.activate(setupCompleted: setupProgress.setupCompleted && !demoMode.isOn)
            }
            .onReceive(NotificationCenter.default.publisher(for: .CKAccountChanged).receive(on: RunLoop.main)) { _ in
                Task { await live.deletion?.checkAccount() }
            }
            .onChange(of: scenePhase, initial: true) { _, phase in
                guard phase == .active else { return }
                SavedLanguageUpdate.run()
                WidgetLanguageReload.run()
            }
            .onChange(of: scenePhase) { oldPhase, newPhase in
                guard oldPhase == .active, newPhase != .active else { return }
                Task { await live.alerts.flushPendingSave() }
            }
            .displayEnvironment()
        }
    }

    private func tabs(session: AppSession) -> some View {
        TabView(selection: Bindable(demoMode.router).selection) {
            Tab("Limits", systemImage: "gauge.with.dots.needle.50percent", value: AppRouter.Tab.limits) {
                LimitsView()
            }
            Tab(
                String(localized: "cost.title", defaultValue: "Cost", locale: DisplayLocale.current, comment: "Tab and screen title"),
                systemImage: "dollarsign.circle",
                value: AppRouter.Tab.cost
            ) {
                CostView()
            }
            Tab("Alerts", systemImage: "bell.badge", value: AppRouter.Tab.alerts) {
                AlertsView()
            }
            Tab("Settings", systemImage: "gearshape", value: AppRouter.Tab.settings) {
                SettingsView(session: session)
            }
        }
        .sheet(item: Bindable(demoMode.router).calendarDraft) { draft in
            ResetCreditEventEditor(event: draft.event)
                .ignoresSafeArea()
        }
        .environment(session.repository)
        .environment(session.costs)
        .environment(session.history)
        .environment(session.alerts)
        .environment(session.budget)
        .environment(session.permission)
        .environment(session.remote)
        .modelContainer(session.container)
    }

    private var registrationKey: RegistrationKey {
        let live = demoMode.live
        return RegistrationKey(
            isActive: scenePhase == .active && !demoMode.isOn,
            hasHeartbeat: live.repository.heartbeat != nil,
            uploadRound: live.deletion?.uploadRound
        )
    }

    private var reconcileKey: ReconcileKey {
        let repository = demoMode.live.repository
        let alerts = demoMode.live.alerts
        return ReconcileKey(
            snapshotGeneratedAt: repository.snapshot?.generatedAt,
            settings: alerts.settings,
            hasKnownSettings: alerts.hasKnownSettings,
            alertKeys: alerts.days.flatMap(\.events).map(\.key)
        )
    }

    private func connectDelegate() {
        let demoMode = demoMode
        let repository = demoMode.live.repository
        let alerts = demoMode.live.alerts
        let scheduler = appDelegate.scheduler
        let permission = demoMode.live.permission
        appDelegate.onRemoteRegistration = { permission.remoteRegistrationFailed = !$0 }
        demoMode.live.deletion?.forgetOthers = { [setupProgress] in
            setupProgress.reset()
            await scheduler.forget()
        }
        appDelegate.onAlertReceived = {
            async let snapshotRefresh = repository.refresh()
            async let alertsRefresh: Void = alerts.refresh()
            _ = await (snapshotRefresh, alertsRefresh)
            await repository.widgetPublisher?.finishPendingWork()
            await scheduler.cancel(forAlerts: alerts.days.flatMap(\.events))
        }
        appDelegate.onAlertPush = { push in
            let primaryLabel = repository.snapshot?.providers.first { $0.provider == push.provider }?.primaryLabel
            await scheduler.handle(push, from: alerts, primaryLabel: primaryLabel)
        }
        appDelegate.onOpenProvider = { provider in
            demoMode.openNotification(provider: provider)
            Task {
                await repository.refresh()
                await alerts.refresh()
            }
        }
    }

    private static func makeContainer() -> ModelContainer {
        let configuration: ModelConfiguration
        if let groupURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup) {
            configuration = ModelConfiguration(schema: schema, url: groupURL.appending(path: "Nisab.store"), cloudKitDatabase: .none)
        } else {
            configuration = ModelConfiguration(schema: schema, cloudKitDatabase: .none)
        }
        do {
            return try ModelContainer(for: schema, configurations: configuration)
        } catch {
            fatalError("Could not open the local store: \(error)")
        }
    }
}

private struct RegistrationKey: Equatable {
    let isActive: Bool
    let hasHeartbeat: Bool
    let uploadRound: Int?
}

private struct PermissionKey: Equatable {
    let isActive: Bool
    let setupCompleted: Bool
}

private struct ReconcileKey: Equatable {
    let snapshotGeneratedAt: Date?
    let settings: AlertSettings
    let hasKnownSettings: Bool
    let alertKeys: [String]
}
