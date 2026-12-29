import Foundation
import NisabCore
import Observation
import SwiftUI

struct CalendarDraft: Identifiable {
    let id = UUID()
    let event: ResetCreditCalendarEvent
}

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
    var calendarDraft: CalendarDraft?
    private(set) var openCount = 0
    private var openCounts: [Tab: Int] = [:]
    private var limitsPaged: String?
    private var alertsPaged: String?
    @ObservationIgnored private var wideTabs: Set<Tab> = []
    @ObservationIgnored private var scrollPlaces: [Tab: ScrollPlaces] = [:]

    func openCount(in tab: Tab) -> Int {
        openCounts[tab, default: 0]
    }

    func places(in tab: Tab) -> ScrollPlaces {
        if let places = scrollPlaces[tab] { return places }
        let places = ScrollPlaces()
        scrollPlaces[tab] = places
        return places
    }

    func resetPaths() {
        limitsPath = []
        alertsPath = []
        limitsPaged = nil
        alertsPaged = nil
        calendarDraft = nil
        scrollPlaces.values.forEach { $0.clear() }
    }

    func openLimits(provider: String?) {
        openCount += 1
        openCounts[.limits, default: 0] += 1
        selection = .limits
        limitsPath = provider.map { [$0] } ?? []
        limitsPaged = nil
        calendarDraft = nil
        clearPlaces(opening: .limits)
    }

    func open(provider: String) {
        openCount += 1
        openCounts[.alerts, default: 0] += 1
        selection = .alerts
        alertsPath = [provider]
        alertsPaged = nil
        calendarDraft = nil
        clearPlaces(opening: .alerts)
    }

    func openAlerts() {
        selection = .alerts
        alertsPath = []
        alertsPaged = nil
    }

    func select(_ provider: String, in tab: Tab, shown: String? = nil) {
        if provider != shown { places(in: tab).clear() }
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

    private func clearPlaces(opening tab: Tab) {
        for other in [Tab.limits, .alerts] where other == tab || !wideTabs.contains(other) {
            places(in: other).clear()
        }
    }

    func listPath(in tab: Tab, isWide: Bool) -> [String] {
        guard !isWide else { return [] }
        switch tab {
        case .limits: return limitsPath
        case .alerts: return alertsPath
        case .cost, .settings: return []
        }
    }

    func setListPath(_ path: [String], in tab: Tab, isWide: Bool) {
        guard !isWide, !wideTabs.contains(tab), path != listPath(in: tab, isWide: false) else { return }
        places(in: tab).clear()
        switch tab {
        case .limits: limitsPath = path
        case .alerts: alertsPath = path
        case .cost, .settings: break
        }
    }

    func listPathBinding(in tab: Tab, isWide: Bool) -> Binding<[String]> {
        Binding(
            get: { self.listPath(in: tab, isWide: isWide) },
            set: { self.setListPath($0, in: tab, isWide: isWide) }
        )
    }

    func setWide(_ isWide: Bool, in tab: Tab, providers: [String]) {
        if isWide {
            wideTabs.insert(tab)
            adoptPaged(in: tab, providers: providers)
        } else if wideTabs.remove(tab) != nil, listPath(in: tab, isWide: false).isEmpty {
            places(in: tab).layoutChanged(isWide: false)
        }
    }

    func notePaged(_ provider: String, in tab: Tab) {
        guard !wideTabs.contains(tab) else { return }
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
