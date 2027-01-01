import NisabCore
import SwiftUI
import UIKit

struct AlertsView: View {
    @Environment(AlertsRepository.self) private var alerts
    @Environment(NotificationPermission.self) private var permission
    @Environment(SnapshotRepository.self) private var snapshotRepository
    @Environment(AppRouter.self) private var router
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.openURL) private var openURL

    var body: some View {
        GeometryReader { proxy in
            panes(listWidth: listWidth(available: proxy.size.width, fold: proxy.fold), fold: proxy.fold)
        }
        .task {
            await permission.requestIfNeeded()
            if snapshotRepository.snapshot == nil {
                await snapshotRepository.refresh()
            }
            await alerts.refresh()
        }
    }

    private func listWidth(available: CGFloat, fold: ClosedRange<CGFloat>?) -> CGFloat? {
        guard sizeClass == .regular else { return nil }
        return PaneWidths.list(available: available, isAccessibilitySize: dynamicTypeSize.isAccessibilitySize, fold: fold)
    }

    private func panes(listWidth: CGFloat?, fold: ClosedRange<CGFloat>?) -> some View {
        let isWide = listWidth != nil
        return ProviderSplitView(title: "Alerts", listWidth: listWidth, fold: fold, path: router.listPathBinding(in: .alerts, isWide: isWide)) {
            list(onSelect: isWide ? { router.select($0, in: .alerts, shown: router.alertsSelection()) } : nil)
                .demoBar(isShown: !isWide)
                .navigationDestination(for: String.self) { provider in
                    if snapshotProviders.contains(provider) {
                        ProviderPagerView(initialProvider: provider, tab: .alerts)
                            .id(router.openCount)
                    } else {
                        noData(provider)
                    }
                }
        } detail: {
            if let provider = router.alertsSelection() {
                Group {
                    if snapshotProviders.contains(provider) {
                        ProviderPane(provider: provider, tab: .alerts)
                            .id(router.openCount(in: .alerts))
                    } else {
                        noData(provider)
                    }
                }
                .navigationTitle(ProviderCardModel.title(for: provider))
                .navigationBarTitleDisplayMode(.inline)
            } else {
                ContentUnavailableView("Choose an alert to see its provider.", systemImage: "bell")
            }
        }
        .onChange(of: isWide, initial: true) { router.setWide(isWide, in: .alerts, providers: snapshotProviders) }
    }

    private func list(onSelect: ((String) -> Void)?) -> some View {
        List {
            banners
            Group {
                if permission.state == .denied {
                    Section {
                        Text("Notifications are off")
                        Button("Open Settings", action: openNotificationSettings).themeLink()
                    }
                }
                if permission.deliveryFailed {
                    Section {
                        Text("Alerts can’t reach this device yet")
                        Button("Try Again") {
                            Task { await permission.refresh() }
                        }
                        .themeLink()
                    } footer: {
                        Text("Check that this device is online and signed in to iCloud.").themeNote()
                    }
                }
                AlertThresholdsSection(providers: providerList)
                AlertHistorySection(days: alerts.days, providers: Set(snapshotProviders), onSelect: onSelect)
            }
            .themeRows()
        }
        .themeScreen()
        .refreshable { await alerts.refresh() }
    }

    private func noData(_ provider: String) -> some View {
        ContentUnavailableView(
            "No data for \(ProviderCardModel.title(for: provider)) yet",
            systemImage: "tray",
            description: Text("Pull to refresh on the Limits tab once your Mac has synced.")
        )
    }

    @ViewBuilder
    private var banners: some View {
        if let error = alerts.lastError {
            StaleBanner(message: error)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
        }
        if alerts.hasUnsavedChanges, alerts.lastError != nil {
            StaleBanner(message: String(localized: "Changes not saved yet", locale: DisplayLocale.current))
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
        }
    }

    private var snapshotProviders: [String] {
        snapshotRepository.snapshot?.providers.map(\.provider) ?? []
    }

    private var providerList: [String] {
        var seen = Set<String>()
        return (snapshotProviders + alerts.settings.disabledProviders).filter { seen.insert($0).inserted }
    }

    private func openNotificationSettings() {
        guard let url = URL(string: UIApplication.openNotificationSettingsURLString) else { return }
        openURL(url)
    }
}
