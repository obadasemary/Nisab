import Foundation
import Observation

@Observable @MainActor
final class ThemeStore {
    let themes: [Theme]
    private(set) var theme: Theme

    @ObservationIgnored var onChange: (Theme) -> Void = { _ in }
    @ObservationIgnored private let defaults: UserDefaults?

    init(defaults: UserDefaults?, themes: [Theme] = Theme.registered) {
        self.defaults = defaults
        self.themes = themes
        let saved = defaults?.string(forKey: SavedTheme.key)
        theme = themes.first { $0.id.rawValue == saved } ?? .classic
    }

    func apply(_ theme: Theme) {
        guard theme != self.theme else { return }
        self.theme = theme
        if let defaults { SavedTheme.save(theme, in: defaults) }
        onChange(theme)
    }
}
