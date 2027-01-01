import Foundation
import SwiftData

@MainActor
struct OpenedApp {
    let demoMode: DemoMode
    let setupProgress: SetupProgress
    let costPreferences: CostPreferences
    var themes = ThemeStore(defaults: nil)

    static func live() -> Self {
        SavedLanguageUpdate.run()
        let defaults = UserDefaults(suiteName: NisabApp.appGroup) ?? .standard
        let live = AppSession.live(container: container(), defaults: defaults)
        let demoMode = DemoMode(live: live, router: AppRouter())
        let themes = ThemeStore(defaults: defaults)
        ThemeWiring(themes: themes, demoMode: demoMode).connect()
        return Self(
            demoMode: demoMode,
            setupProgress: SetupProgress(defaults: defaults, cachedSnapshot: live.repository.snapshot, cachedHistory: live.history.points),
            costPreferences: CostPreferences(defaults: defaults),
            themes: themes
        )
    }

    private static func container() -> ModelContainer {
        do {
            return try LocalStore.open(at: LocalStore.url)
        } catch {
            fatalError("Could not open the local store: \(error)")
        }
    }
}
