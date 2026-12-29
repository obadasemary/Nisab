import Foundation
import Testing
@testable import Nisab

@MainActor
final class RefreshRig {
    let base: FollowRig
    let scheduler = FakeRefreshScheduler()
    let refreshes = CallCounter()
    private(set) var refresh: FollowRefresh?
    private(set) var lines: [String] = []

    init() throws {
        base = try FollowRig()
        try base.publish(["claude": 20, "cursor": 90])
        connect()
    }

    func connect() {
        let refresh = FollowRefresh(scheduler: scheduler, follow: base.follow, defaults: base.defaults, now: { [base] in base.now }, log: { [weak self] in
            self?.lines.append($0)
        })
        refresh.work = { [base, refreshes] in
            refreshes.count += 1
            await base.repository.refresh()
        }
        refresh.connect()
        refresh.register()
        self.refresh = refresh
    }

    func relaunch(isEnabled: Bool = true) {
        base.relaunch(isEnabled: isEnabled)
        connect()
    }

    func start() async {
        #expect(await base.start("claude", "cursor") == .started)
    }

    func waitForTheFetch(after count: Int) async {
        await eventually { base.cloud.fetchCount > count }
    }
}
