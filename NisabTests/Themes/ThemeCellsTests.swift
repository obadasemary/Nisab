import NisabCore
import SwiftUI
import Testing
import UIKit
import WidgetKit
@testable import Nisab

@Suite(.serialized) @MainActor
struct ThemeCellsTests {
    private static let fill = Color(red: 1, green: 0, blue: 1)

    private func filled(_ fraction: Double, _ place: ThemeBarStyle.Place, _ direction: LayoutDirection) throws -> [Bool] {
        let bar = ThemeBar(fraction: fraction, fill: .state(Self.fill), place: place)
            .environment(\.theme, ThemeFixtures.cells).environment(\.layoutDirection, direction).background(.white)
        let renderer = ImageRenderer(content: bar)
        renderer.proposedSize = ProposedViewSize(width: 238, height: nil)
        renderer.scale = 2
        let image = try #require(renderer.cgImage)
        var columns = Array(repeating: false, count: image.width)
        _ = try FollowRendering.count(image) { x, y, pixel in
            if y == image.height / 2 { columns[x] = pixel[0] > 200 && pixel[1] < 60 && pixel[2] > 200 }
            return false
        }
        return direction == .leftToRight ? columns : columns.reversed()
    }

    @Test(arguments: ThemeBarStyle.Place.allCases, [LayoutDirection.leftToRight, .rightToLeft])
    func onlyAUsedUpLimitFillsEveryBlock(_ place: ThemeBarStyle.Place, _ direction: LayoutDirection) throws {
        let all = try filled(1, place, direction)
        #expect(all.last ?? false)
        for fraction in [0.95, 0.98, 0.999] {
            let almost = try filled(fraction, place, direction)
            #expect(!(almost.last ?? true) && almost.count { $0 } < all.count { $0 }, "\(fraction)")
        }
    }

    @Test(arguments: ThemeBarStyle.Place.allCases)
    func theFirstUseIsSeen(_ place: ThemeBarStyle.Place) throws {
        #expect(try filled(0, place, .leftToRight).allSatisfy { !$0 })
        #expect(try filled(0.001, place, .leftToRight).count { $0 } >= 4)
    }

    @Test(arguments: [LayoutDirection.leftToRight, .rightToLeft])
    func theLastBlockIsPartlyFilled(_ direction: LayoutDirection) throws {
        let columns = try filled(10.5 / 24, .limit, direction)
        #expect(columns.count { $0 } == 10 * 16 + 8)
        #expect(columns[207] && !columns[208])
    }

    @Test func anActivityHasAsManyBlocksAsTheApp() throws {
        func blocks(_ place: ThemeBarStyle.Place) throws -> Int {
            let columns = try filled(1, place, .leftToRight)
            return zip([false] + columns, columns).count { !$0 && $1 }
        }
        #expect(try blocks(.limit) == 24 && blocks(.activity) == 24 && blocks(.activityWeek) == 24)
        #expect(try blocks(.widget) == 12 && blocks(.widgetRectangle) == 12)
    }

    @Test(arguments: FollowSamples.languages)
    func anOldReadingKeepsItsTimeOnTheLockScreen(_ language: String) throws {
        let snapshot = try #require(WidgetSamples.snapshot(at: WidgetTestData.now, usedPercent: 100))
        let locale = FollowSamples.locale(language), later = WidgetTestData.now.addingTimeInterval(86_400)
        func cut(_ theme: Theme) -> Int {
            let content = WidgetContent(snapshot: snapshot, maximumProviderCount: 1, now: later, locale: locale)
            let view = WidgetFace(entry: WidgetReadingEntry(date: later, content: content), family: .accessoryRectangular)
                .frame(width: 172, height: 76).widgetTheme(theme, isAccessory: true).typesettingLanguage(locale.language)
            return FollowRendering.measure(view, width: 172, locale: locale, size: .large).cut
        }
        #expect(cut(ThemeFixtures.cells) <= cut(.classic))
    }
}
