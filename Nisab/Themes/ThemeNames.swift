import SwiftUI

extension ThemeID {
    var name: Text {
        switch self {
        case .classic: Text("Classic", comment: "Name of a theme: the look Nisab always had")
        case .ink: Text("Ink", comment: "Name of a theme: black ink on white, without boxes")
        case .midnight: Text("Midnight", comment: "Name of a theme: pure black, always dark")
        case .paper: Text("Paper", comment: "Name of a theme: warm paper, ruled lines and book letters")
        case .terminal: Text("Terminal", comment: "Name of a theme: fixed-width letters and bars made of blocks, as in a command line")
        case .aurora: Text("Aurora", comment: "Name of a theme: the colours of the northern lights")
        case .sand: Text("Sand", comment: "Name of a theme: the colours of golden dunes")
        case .violet: Text("Violet", comment: "Name of a theme: one violet accent on a plain page")
        case .solarized: Text("Solarized", comment: "Name of a theme: a known colour palette for code editors")
        }
    }

    var summary: Text {
        switch self {
        case .classic: Text("The look people already know. Stays the default.", comment: "Describes the theme Classic")
        case .ink: Text("For people who want calm: no boxes, almost no colour.", comment: "Describes the theme Ink")
        case .midnight: Text("For OLED screens at night: pure black, big thin numbers. Dark only.", comment: "Describes the theme Midnight")
        case .paper: Text("For readers: warm paper, ruled lines, serif letters.", comment: "Describes the theme Paper")
        case .terminal: Text("For developers: fixed-width numbers and block meters.", comment: "Describes the theme Terminal")
        case .aurora: Text("For people who like colour: a bright sky, round letters, thick bars.", comment: "Describes the theme Aurora")
        case .sand: Text("For people who want warmth: golden dunes, soft round shapes.", comment: "Describes the theme Sand")
        case .violet: Text("For people who like a clean document look with one violet accent.", comment: "Describes the theme Violet")
        case .solarized: Text("For developers who use this palette in their editor already.", comment: "Describes the theme Solarized")
        }
    }
}
