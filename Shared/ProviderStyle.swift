import SwiftUI

enum ProviderStyle {
    static func accent(_ provider: String) -> Color {
        switch provider {
        case "claude": Color(red: 0xCC / 255, green: 0x7C / 255, blue: 0x5E / 255)
        case "codex": Color(red: 0x7A / 255, green: 0x8C / 255, blue: 0xF0 / 255)
        case "cursor": Color(red: 0x5B / 255, green: 0xC8 / 255, blue: 0xB0 / 255)
        case "antigravity": Color(red: 0xE0 / 255, green: 0xAC / 255, blue: 0x3F / 255)
        default: .secondary
        }
    }
}
