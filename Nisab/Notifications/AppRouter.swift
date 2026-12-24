import Observation

@Observable @MainActor
final class AppRouter {
    enum Tab: Hashable {
        case limits
        case cost
        case alerts
        case settings
    }

    var selection: Tab = .limits
    var limitsPath: [String] = [] {
        didSet { if limitsPath != oldValue { limitsPaged = nil } }
    }
    var alertsPath: [String] = [] {
        didSet { if alertsPath != oldValue { alertsPaged = nil } }
    }
    private(set) var openCount = 0
    private var limitsPaged: String?
    private var alertsPaged: String?

    func resetPaths() {
        limitsPath = []
        alertsPath = []
        limitsPaged = nil
        alertsPaged = nil
    }

    func openLimits(provider: String?) {
        openCount += 1
        selection = .limits
        limitsPath = provider.map { [$0] } ?? []
        limitsPaged = nil
    }

    func open(provider: String) {
        openCount += 1
        selection = .alerts
        alertsPath = [provider]
        alertsPaged = nil
    }

    func select(_ provider: String, in tab: Tab) {
        switch tab {
        case .limits:
            limitsPath = [provider]
            limitsPaged = nil
        case .alerts:
            alertsPath = [provider]
            alertsPaged = nil
        case .cost, .settings: break
        }
    }

    func notePaged(_ provider: String, in tab: Tab) {
        switch tab {
        case .limits: limitsPaged = provider
        case .alerts: alertsPaged = provider
        case .cost, .settings: break
        }
    }

    func adoptPaged(in tab: Tab, providers: [String]) {
        switch tab {
        case .limits:
            if let limitsPaged, !limitsPath.isEmpty, providers.contains(limitsPaged) { limitsPath = [limitsPaged] }
            limitsPaged = nil
        case .alerts:
            if let alertsPaged, !alertsPath.isEmpty, providers.contains(alertsPaged) { alertsPath = [alertsPaged] }
            alertsPaged = nil
        case .cost, .settings: break
        }
    }

    func limitsSelection(providers: [String]) -> String? {
        [limitsPaged, limitsPath.first].compactMap(\.self).first(where: providers.contains) ?? providers.first
    }

    func alertsSelection() -> String? {
        alertsPaged ?? alertsPath.first
    }
}
