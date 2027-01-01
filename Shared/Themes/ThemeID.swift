enum ThemeID: String, CaseIterable, Codable, Sendable {
    case classic, ink, midnight, paper, terminal, aurora, sand, violet, solarized

    var theme: Theme? {
        switch self {
        case .classic: .classic
        case .ink: .ink
        case .midnight: .midnight
        case .paper: .paper
        case .terminal: .terminal
        case .aurora: .aurora
        case .sand: .sand
        case .violet: .violet
        case .solarized: .solarized
        }
    }
}
