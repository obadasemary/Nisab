import Foundation
import SwiftUI
import Testing
@testable import Nisab

@Suite struct ThemeColorTests {
    struct Look: Sendable, CustomTestStringConvertible {
        let theme: Theme
        let scheme: ColorScheme
        let isIncreasedContrast: Bool

        var palette: ThemePalette { theme.palette(scheme, isIncreasedContrast: isIncreasedContrast) }
        var testDescription: String { "\(theme.id.rawValue), \(scheme == .dark ? "dark" : "light")\(isIncreasedContrast ? ", increased contrast" : "")" }
    }

    struct Check: CustomStringConvertible {
        let what: String
        let value: Double
        let needed: Double

        var description: String { "\(what): \((value * 100).rounded(.down) / 100), needs \(needed)" }
    }

    private static func looks(_ themes: [Theme]) -> [Look] {
        themes.flatMap { theme in
            (theme.isDarkOnly ? [ColorScheme.dark] : [.light, .dark]).flatMap { scheme in
                [false, true].map { Look(theme: theme, scheme: scheme, isIncreasedContrast: $0) }
            }
        }
    }

    private static let all = looks(ThemeFixtures.shown)
    private static let corrected = all.filter { $0.theme.id != .classic || $0.isIncreasedContrast }

    @Test(arguments: corrected)
    func everythingCanBeRead(_ look: Look) {
        for check in Self.texts(look) + Self.bars(look) + Self.controls(look) + Self.widgets(look) {
            #expect(check.value >= check.needed, "\(check)")
        }
    }

    @Test(arguments: corrected)
    func providersCanBeToldApart(_ look: Look) {
        let separation = Self.separation(look.palette)
        #expect(separation.normal >= 15, "normal vision \(separation.normal)")
        #expect(separation.colorBlind >= 8, "color blind \(separation.colorBlind)")
    }

    @Test func classicKeepsItsKnownWeakColors() {
        let look = Look(theme: .classic, scheme: .light, isIncreasedContrast: false)
        let failed = (Self.texts(look) + Self.bars(look)).filter { $0.value < $0.needed }.map(\.what)
        #expect(failed.contains("secondary on card"))
        #expect(failed.contains("good on card"))
        #expect(failed.contains("warning on card"))
        #expect(failed.contains("cursor on card"))
        #expect(!failed.contains("text on card"))
    }

    @Test func increasedContrastChangesOnlyWeakClassicColors() {
        for scheme in [ColorScheme.light, .dark] {
            let normal = Theme.classic.palette(scheme), corrected = Theme.classic.palette(scheme, isIncreasedContrast: true)
            #expect(normal.page == corrected.page && normal.card == corrected.card && normal.text == corrected.text)
            #expect(normal.providers != corrected.providers && normal.secondary != corrected.secondary)
        }
    }

    private static func texts(_ look: Look) -> [Check] {
        let palette = look.palette
        let cards = palette.page.map { palette.card.over($0) }
        let everywhere = [("text", palette.text), ("secondary", palette.secondary), ("tint", palette.tint)]
        let onCards = everywhere + [("good", palette.good), ("warning", palette.warning), ("critical", palette.critical)]
        return onCards.map { Check(what: "\($0) on card", value: lowest($1, cards), needed: 4.5) }
            + everywhere.map { Check(what: "\($0) on page", value: lowest($1, palette.page), needed: 4.5) }
            + [Check(what: "text on tint", value: palette.textOnTint.contrast(with: palette.tint), needed: 4.5)]
    }

    private static func controls(_ look: Look) -> [Check] {
        let palette = look.palette
        let button = Check(what: "label on a tinted button", value: lowest(palette.buttonLabel(look.scheme), palette.buttonFills(look.scheme)), needed: 4.5)
        guard !look.theme.usesSystemColors else { return [button] }
        return [button, Check(what: "text on the chosen segment", value: palette.text.contrast(with: palette.selectedSegment(look.scheme)), needed: 4.5)]
    }

    private static func widgets(_ look: Look) -> [Check] {
        let palette = look.palette
        guard let cover = palette.widgetCover else { return [] }
        let below = palette.page.map { cover.over($0) }
        let texts = [
            ("text", palette.text), ("secondary", palette.secondary), ("good", palette.good), ("warning", palette.warning), ("critical", palette.critical)
        ]
        let ends = palette.providerEnds
        let bars = ProviderColors.known.flatMap { name in [(name, palette.providers[name])] + (ends.map { [("end of \(name)", $0[name])] } ?? []) }
        return texts.map { Check(what: "\($0) on the widget", value: lowest($1, below), needed: 4.5) }
            + bars.map { Check(what: "\($0) on the widget", value: lowest($1, below), needed: 3) }
    }

    private static func bars(_ look: Look) -> [Check] {
        let (theme, palette) = (look.theme, look.palette)
        let cards = palette.page.map { palette.card.over($0) }
        let hasTextLine = switch theme.bar.shape {
        case .endDot, .ruled: true
        case .capsule, .rounded, .outline, .cells: false
        }
        var checks = hasTextLine ? [Check(what: "line on track", value: palette.text.contrast(with: palette.track), needed: 3)] : []
        for name in ProviderColors.known + ["gemini"] {
            let color = palette.providers[name]
            let shades = [color] + (palette.providerEnds.map { [$0[name]] } ?? [])
            let track: ThemeColor
            let islandTrack: ThemeColor
            if case let .provider(opacity, onIsland) = theme.bar.track {
                track = color.opacity(opacity).over(palette.solidCard)
                islandTrack = color.opacity(onIsland).over(.black)
            } else {
                track = palette.track
                islandTrack = if case .outline = theme.bar.shape { 0x000000 } else { 0x262626 }
            }
            checks += shades.flatMap { shade in
                [Check(what: "\(name) on card", value: lowest(shade, cards), needed: 3), Check(what: "\(name) on track", value: shade.contrast(with: track), needed: 3)]
                    + (look.scheme == .dark ? [
                        Check(what: "\(name) on island", value: shade.contrast(with: .black), needed: 4.5),
                        Check(what: "\(name) on island track", value: shade.contrast(with: islandTrack), needed: 3)
                    ] : [])
            }
        }
        return checks
    }

    private static func lowest(_ color: ThemeColor, _ below: [ThemeColor]) -> Double {
        below.map { color.contrast(with: $0) }.min() ?? 0
    }

    private static let protan: [SIMD3<Double>] = [[0.152286, 1.052583, -0.204868], [0.114503, 0.786281, 0.099216], [-0.003882, -0.048116, 1.051998]]
    private static let deutan: [SIMD3<Double>] = [[0.367322, 0.860646, -0.227968], [0.280085, 0.672501, 0.047413], [-0.011820, 0.042940, 0.968881]]
    private static let everyColor: [SIMD3<Double>] = [[1, 0, 0], [0, 1, 0], [0, 0, 1]]

    private static func separation(_ palette: ThemePalette) -> (normal: Double, colorBlind: Double) {
        let colors = ProviderColors.known.map { palette.providers[$0] }
        func closest(_ sight: [SIMD3<Double>]) -> Double {
            let seen = colors.map { perceived($0, sight) }
            return seen.indices.flatMap { first in
                seen.indices.dropFirst(first + 1).map { second in
                    let difference = seen[first] - seen[second]
                    return (difference * difference).sum().squareRoot() * 100
                }
            }.min() ?? 0
        }
        return (closest(everyColor), min(closest(protan), closest(deutan)))
    }

    private static func perceived(_ color: ThemeColor, _ sight: [SIMD3<Double>]) -> SIMD3<Double> {
        func linear(_ value: Double) -> Double { value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4) }
        func dot(_ first: SIMD3<Double>, _ second: SIMD3<Double>) -> Double { (first * second).sum() }
        let light = SIMD3(linear(color.red), linear(color.green), linear(color.blue))
        let seen = SIMD3(dot(sight[0], light), dot(sight[1], light), dot(sight[2], light)).clamped(lowerBound: .zero, upperBound: .one)
        let cones = SIMD3(
            cbrt(dot([0.4122214708, 0.5363325363, 0.0514459929], seen)), cbrt(dot([0.2119034982, 0.6806995451, 0.1073969566], seen)),
            cbrt(dot([0.0883024619, 0.2817188376, 0.6299787005], seen))
        )
        return [
            dot([0.2104542553, 0.7936177850, -0.0040720468], cones), dot([1.9779984951, -2.4285922050, 0.4505937099], cones),
            dot([0.0259040371, 0.7827717662, -0.8086757660], cones)
        ]
    }
}
