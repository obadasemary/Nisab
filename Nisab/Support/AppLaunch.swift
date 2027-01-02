import Observation
import os
import UIKit

@Observable @MainActor
final class AppLaunch {
    private static let logger = Logger(subsystem: "com.SamuraiStudios.Nisab", category: "launch")

    private(set) var app: OpenedApp?
    @ObservationIgnored private(set) var heldStops: Task<Void, Never>?

    @ObservationIgnored private let canOpen: @MainActor () -> Bool
    @ObservationIgnored private let client: any ActivityClient
    @ObservationIgnored private let make: @MainActor () -> OpenedApp
    @ObservationIgnored private var delegate: AppDelegate?
    @ObservationIgnored private var stops: [Bool] = []
    @ObservationIgnored private var stopWaiting: (() -> Void)?

    init(
        canOpen: @escaping @MainActor () -> Bool = {
            LocalStore.canOpen(LocalStore.url, isProtectedDataAvailable: UIApplication.shared.isProtectedDataAvailable)
        },
        client: any ActivityClient = SystemActivityClient(),
        make: @escaping @MainActor () -> OpenedApp = OpenedApp.live
    ) {
        self.canOpen = canOpen
        self.client = client
        self.make = make
    }

    func finish(_ delegate: AppDelegate, center: NotificationCenter = .default) {
        self.delegate = delegate
        delegate.isOpen = { [weak self] in self?.open() != nil }
        if open() == nil { wait(for: center) }
    }

    @discardableResult func open() -> OpenedApp? {
        if let app { return app }
        guard let delegate, canOpen() else { return nil }
        let app = make()
        self.app = app
        stopWaiting?()
        stopWaiting = nil
        DelegateWiring(demoMode: app.demoMode, setupProgress: app.setupProgress).launch(delegate)
        FollowWiring(demoMode: app.demoMode).connect()
        AccountWiring(live: app.demoMode.live).connect()
        finishStops(in: app)
        return app
    }

    private func wait(for center: NotificationCenter) {
        Self.logger.notice("The phone has not been unlocked since it started. Waiting.")
        SystemRefreshScheduler.listen { [weak self] in self?.open() }
        StopFollowingIntent.stop = { [weak self] isSample in
            guard let self else { return }
            if let app = open() {
                await app.demoMode.stopFollowing(isSample: isSample)
            } else {
                stops.append(isSample)
                await removeCards(isSample: isSample)
            }
        }
        ContinueFollowingIntent.continueFollowing = { [weak self] in await self?.open()?.demoMode.continueFollowing() }
        let names = [
            UIApplication.protectedDataDidBecomeAvailableNotification, UIApplication.willEnterForegroundNotification,
            UIApplication.didBecomeActiveNotification,
        ]
        let observers = names.map { name in
            center.addObserver(forName: name, object: nil, queue: nil) { [weak self] _ in
                MainActor.assumeIsolated { _ = self?.open() }
            }
        }
        stopWaiting = { observers.forEach(center.removeObserver) }
    }

    private func removeCards(isSample: Bool) async {
        for card in await client.follows() where card.isSample == isSample {
            await client.remove(card.id)
        }
    }

    private func finishStops(in app: OpenedApp) {
        guard !stops.isEmpty else { return }
        let stops = stops
        self.stops = []
        heldStops = Task {
            for isSample in stops {
                await app.demoMode.stopFollowing(isSample: isSample)
            }
        }
    }
}
