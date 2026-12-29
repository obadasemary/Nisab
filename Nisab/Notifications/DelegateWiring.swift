import NisabCore

@MainActor
struct DelegateWiring {
    let demoMode: DemoMode
    let setupProgress: SetupProgress

    func launch(_ delegate: AppDelegate) {
        connect(delegate)
        demoMode.live.followRefresh?.register()
    }

    func connect(_ delegate: AppDelegate) {
        let demoMode = demoMode
        let repository = demoMode.live.repository
        let alerts = demoMode.live.alerts
        let scheduler = delegate.scheduler
        let defaults = delegate.settingsDefaults
        let permission = demoMode.live.permission
        delegate.onRemoteRegistration = { permission.remoteRegistrationFailed = !$0 }
        demoMode.live.deletion?.forgetOthers = { [setupProgress] in
            setupProgress.reset()
            await scheduler.forget()
        }
        delegate.follow = demoMode.live.follow.isEnabled ? demoMode.live.follow : nil
        delegate.readingDate = { repository.snapshot?.generatedAt }
        let refresh: @MainActor () async -> Void = {
            async let snapshotRefresh = repository.refresh()
            async let alertsRefresh: Void = alerts.refresh()
            _ = await (snapshotRefresh, alertsRefresh)
            await repository.widgetPublisher?.finishPendingWork()
            await scheduler.cancel(forAlerts: alerts.days.flatMap(\.events))
        }
        delegate.onAlertReceived = refresh
        demoMode.live.followRefresh?.work = refresh
        delegate.onAlertPush = { push in
            let primaryLabel = repository.snapshot?.providers.first { $0.provider == push.provider }?.primaryLabel
            if !alerts.hasKnownSettings, let settings = AlertSettingsMirror.read(from: defaults) {
                await scheduler.handle(push, settings: settings, primaryLabel: primaryLabel)
            } else {
                await scheduler.handle(push, from: alerts, primaryLabel: primaryLabel)
            }
        }
        delegate.onOpenProvider = { provider in
            demoMode.openNotification(provider: provider)
            Task {
                await repository.refresh()
                await alerts.refresh()
            }
        }
    }
}
