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

    @State private var launch: AppLaunch

    init() {
        let launch = AppLaunch()
        _launch = State(initialValue: launch)
        AppDelegate.onLaunch = { launch.finish($0) }
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                if let app = launch.app {
                    AppContent(app: app, appDelegate: appDelegate, scenePhase: scenePhase)
                }
            }
            .onOpenURL { url in
                guard let app = launch.open() else { return }
                Task { await app.demoMode.openWidget(url) }
            }
        }
    }
}
