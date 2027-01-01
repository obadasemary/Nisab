import WidgetKit

@MainActor
struct ThemeWiring {
    let themes: ThemeStore
    let demoMode: DemoMode
    var client: any ActivityClient = SystemActivityClient()
    var reloadWidgets: () -> Void = { WidgetCenter.shared.reloadTimelines(ofKind: WidgetData.kind) }

    func connect() {
        let follows = [demoMode.live.follow, demoMode.sampleFollow]
        follows.forEach { $0.theme = themes.theme.savedName }
        themes.onChange = { [client, reloadWidgets] theme in
            reloadWidgets()
            follows.forEach { $0.show(theme: theme.savedName) }
            Task { await client.showReturns(theme: theme.savedName) }
        }
    }
}
