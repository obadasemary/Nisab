import CloudKit
import NisabCore
import SwiftData
import SwiftUI

struct AppContent: View {
    let app: OpenedApp
    let appDelegate: AppDelegate
    let scenePhase: ScenePhase

    private var demoMode: DemoMode { app.demoMode }
    private var setupProgress: SetupProgress { app.setupProgress }
    private var costPreferences: CostPreferences { app.costPreferences }

    var body: some View {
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
            DelegateWiring(demoMode: demoMode, setupProgress: setupProgress).connect(appDelegate)
        }
        .onChange(of: demoMode.hasLiveSetupEvidence, initial: true) { _, hasEvidence in
            setupProgress.recordCompletion(if: hasEvidence)
        }
        .task(id: ReturnKey(
            settings: live.alerts.settings, hasKnownSettings: live.alerts.hasKnownSettings, permission: live.permission.state,
            isActive: scenePhase == .active
        )) {
            await live.returns?.plan()
        }
        .task(id: reconcileKey) {
            await appDelegate.scheduler.reconcile(snapshot: live.repository.snapshot, alerts: live.alerts)
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            await live.deletion?.checkAccount()
            await live.alerts.refresh()
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            await demoMode.appBecameActive()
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
            Task { await live.follow.checkAccount() }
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
        .appTheme(app.themes)
        .displayEnvironment()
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

private struct ReturnKey: Equatable {
    let settings: AlertSettings
    let hasKnownSettings: Bool
    let permission: NotificationPermission.State
    let isActive: Bool
}

private struct ReconcileKey: Equatable {
    let snapshotGeneratedAt: Date?
    let settings: AlertSettings
    let hasKnownSettings: Bool
    let alertKeys: [String]
}
