import Foundation
import Testing
@testable import Nisab

@Suite @MainActor
struct WidgetLanguageReloadTests {
    @Test func reloadsOnlyWhenTheLanguageChanged() throws {
        let name = "WidgetLanguageReloadTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        var reloads = 0
        let reload = { reloads += 1 }

        WidgetLanguageReload.run(language: "en", defaults: defaults, reload: reload)
        #expect(reloads == 1)
        WidgetLanguageReload.run(language: "en", defaults: defaults, reload: reload)
        #expect(reloads == 1)
        WidgetLanguageReload.run(language: "ar", defaults: defaults, reload: reload)
        #expect(reloads == 2)
        WidgetLanguageReload.run(language: "ar", defaults: defaults, reload: reload)
        #expect(reloads == 2)
    }
}
