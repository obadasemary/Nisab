import Foundation
import Observation

@Observable @MainActor
final class DemoMode {
    let live: AppSession
    let router: AppRouter
    private let now: () -> Date
    @ObservationIgnored private var pendingStart: Task<Void, Never>?
    @ObservationIgnored private var widgetLink: WidgetLink?
    private(set) var session: AppSession?
    var showsStartError = false

    init(live: AppSession, router: AppRouter, now: @escaping () -> Date = Date.init) {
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
            let sample = try AppSession.demo(now: now())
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
        session = sample
    }

    func stop() {
        guard isOn || pendingStart != nil else { return }
        pendingStart?.cancel()
        pendingStart = nil
        router.resetPaths()
        session = nil
        live.repository.widgetPublisher?.resume()
    }

    func openWidget(_ url: URL) async {
        guard let link = WidgetLink(url: url) else { return }
        widgetLink = link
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

    func openNotification(provider: String) {
        stop()
        router.open(provider: provider)
    }
}
