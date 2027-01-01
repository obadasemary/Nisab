import Foundation
import NisabCore
import Observation

@Observable @MainActor
final class DemoMode {
    let live: AppSession
    let router: AppRouter
    private let now: () -> Date
    @ObservationIgnored private var pendingStart: Task<Void, Never>?
    @ObservationIgnored private var widgetLink: WidgetLink?
    @ObservationIgnored private var opening: WidgetLink?
    private(set) var session: AppSession?
    var showsStartError = false

    let sampleFollow: FollowController
    @ObservationIgnored private(set) var leaving: Task<Void, Never>?

    init(live: AppSession, router: AppRouter, sampleFollow: FollowController? = nil, now: @escaping () -> Date = Date.init) {
        self.sampleFollow = sampleFollow ?? .sample(client: SystemActivityClient(), now: now)
        self.live = live
        self.router = router
        self.now = now
    }

    var isOn: Bool { session != nil }
    var activeSession: AppSession { session ?? live }

    var hasLiveSetupEvidence: Bool {
        SetupProgress.hasCompletionEvidence(snapshot: live.repository.snapshot, history: live.history.points)
    }

    func limitsScreen(setupProgress: SetupProgress) -> LimitsScreen {
        let session = activeSession
        return LimitsScreen(
            snapshot: session.repository.snapshot,
            heartbeat: session.repository.heartbeat,
            setupCompleted: isOn || setupProgress.setupCompleted || hasLiveSetupEvidence
        )
    }

    func displayDate(at date: Date) -> Date {
        session?.sampleDate ?? date
    }

    func start() {
        guard !isOn, pendingStart == nil else { return }
        do {
            let sample = try AppSession.demo(now: now(), follow: sampleFollow)
            if let write = live.repository.widgetPublisher?.pause() {
                pendingStart = Task { [weak self] in
                    await write.value
                    guard !Task.isCancelled else { return }
                    self?.pendingStart = nil
                    self?.show(sample)
                }
            } else {
                show(sample)
            }
        } catch {
            showsStartError = true
        }
    }

    private func show(_ sample: AppSession) {
        router.resetPaths()
        live.registrar?.pause()
        session = sample
        if let opening { openSample(opening) }
        opening = nil
    }

    func stop() {
        guard isOn || pendingStart != nil else { return }
        opening = nil
        if isOn {
            let hasHeldSave = live.registrar?.resume() ?? false
            leaving = Task { [sampleFollow, live] in
                await sampleFollow.stop()
                guard hasHeldSave else { return }
                await live.registrar?.register()
                await live.permission.refresh()
            }
        }
        pendingStart?.cancel()
        pendingStart = nil
        router.resetPaths()
        session = nil
        live.repository.widgetPublisher?.resume()
    }

    func openWidget(_ url: URL) async {
        guard let link = WidgetLink(url: url) else { return }
        widgetLink = link
        if link.isSample {
            openSample(link)
            return
        }
        stop()
        let repository = live.repository
        if let provider = link.provider, repository.snapshot?.providers.contains(where: { $0.provider == provider }) == true {
            router.openLimits(provider: provider)
            return
        }

        router.openLimits(provider: nil)
        guard let provider = link.provider, let reading = await repository.loadWidgetReading(),
              widgetLink == link, !isOn, pendingStart == nil, router.selection == .limits, router.limitsPath.isEmpty,
              reading.providers.contains(where: { $0.provider == provider }) else { return }
        repository.useWidgetReading(reading)
        if repository.snapshot?.providers.contains(where: { $0.provider == provider }) == true {
            router.openLimits(provider: provider)
        }
    }

    private func openSample(_ link: WidgetLink) {
        guard let session else {
            opening = link
            start()
            return
        }
        let providers = session.repository.snapshot?.providers.map(\.provider) ?? []
        router.openLimits(provider: link.provider.flatMap { providers.contains($0) ? $0 : nil })
    }

    var canNotifyReturns: Bool { isOn || live.permission.state.mayNotify }

    func followUpdates(for choice: FollowChoice, canRefreshInBackground: Bool) -> FollowUpdates? {
        guard !isOn, live.follow.status != .notAllowed else { return nil }
        return FollowUpdates(
            choice: choice, snapshot: live.repository.snapshot, settings: live.alerts.hasKnownSettings ? live.alerts.settings : nil,
            permission: live.permission.state, canRefreshInBackground: canRefreshInBackground,
            announce: live.follow.settings.announce
        )
    }

    func startFollowing(_ choice: FollowChoice) async -> FollowController.StartResult {
        guard isOn else {
            return await live.follow.start(choice) { [live] in await live.repository.newFollowReadings() }
        }
        let result = await sampleFollow.start(choice) { DemoData(now: now().addingTimeInterval(-60)).snapshot.followReadings }
        if result == .started { await ReturnPreview.schedule(for: choice, now: now()) }
        return result
    }

    func stopFollowing(isSample: Bool) async {
        await (isSample ? sampleFollow : live.follow).stop()
    }

    func resumeFollowing() async {
        await live.follow.resume()
        await sampleFollow.resume()
    }

    func renewFollowing() async {
        await live.follow.resume { [live] in live.repository.snapshot?.followReadings ?? [:] }
        await sampleFollow.resume()
    }

    func continueFollowing() async {
        guard await live.follow.continueFollowing(with: { [live] in live.repository.snapshot?.followReadings ?? [:] }) else { return }
        await live.repository.refresh()
    }

    func appBecameActive() async {
        await renewFollowing()
        guard live.follow.status == .following, isOn || router.selection != .limits else { return }
        await live.repository.refresh()
    }

    func openNotification(provider: String) {
        stop()
        router.open(provider: provider)
    }
}
