import SwiftUI

struct ThemeColor: Equatable, Sendable, ExpressibleByIntegerLiteral {
    let red: Double
    let green: Double
    let blue: Double
    let opacity: Double

    init(_ hex: UInt32, opacity: Double = 1) {
        self.init(red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255, opacity: opacity)
    }

    init(integerLiteral value: UInt32) {
        self.init(value)
    }

    private init(red: Double, green: Double, blue: Double, opacity: Double) {
        self.red = red
        self.green = green
        self.blue = blue
        self.opacity = opacity
    }

    static let black: ThemeColor = 0x000000
    static let white: ThemeColor = 0xFFFFFF

    var color: Color { Color(red: red, green: green, blue: blue, opacity: opacity) }

    func opacity(_ opacity: Double) -> ThemeColor {
        ThemeColor(red: red, green: green, blue: blue, opacity: opacity)
    }

    func over(_ below: ThemeColor) -> ThemeColor {
        func mix(_ above: Double, _ below: Double) -> Double { above * opacity + below * (1 - opacity) }
        return ThemeColor(red: mix(red, below.red), green: mix(green, below.green), blue: mix(blue, below.blue), opacity: 1)
    }

    func contrast(with other: ThemeColor) -> Double {
        let levels = [luminance, other.luminance].sorted()
        return (levels[1] + 0.05) / (levels[0] + 0.05)
    }

    private var luminance: Double {
        func linear(_ value: Double) -> Double { value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }
}
