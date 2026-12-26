import CoreGraphics
import Foundation
import NisabCore
import SwiftUI
import Testing
@testable import Nisab

@Suite @MainActor
struct WidgetCircleTests {
    private nonisolated static let translations = Bundle.main.localizations.filter { $0 != "en" && $0 != "Base" }.sorted()

    @Test(arguments: ["en"] + translations)
    func ringStartsAtTheTopAndRunsClockwise(language: String) throws {
        let image = try render(Self.content(usage: #"{"primary":{"usedPercent":25}}"#), language: language)
        let half = CGFloat(image.width / 2)
        let gap: CGFloat = 6
        let size = half - gap
        let topRight = CGRect(x: half + gap, y: 0, width: size, height: size)
        let others = [
            CGRect(x: 0, y: 0, width: size, height: size),
            CGRect(x: 0, y: half + gap, width: size, height: size),
            CGRect(x: half + gap, y: half + gap, width: size, height: size)
        ]
        #expect(try ShareImageFixture.brandMarkPixelCount(image, in: topRight) > 500)
        for quarter in others {
            #expect(try ShareImageFixture.brandMarkPixelCount(image, in: quarter) == 0)
        }
    }

    @Test(arguments: translations, [Sample.noUsage, .unavailable, .noData, .oldReading, .longCountdown])
    func translatedTextStaysClearOfTheRing(language: String, sample: Sample) throws {
        let image = try render(sample.content(), language: language)
        let whole = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        #expect(try ShareImageFixture.markedPixelCount(image, in: whole) > 100)
        #expect(try ShareImageFixture.markedPixelCount(try coveringTheInside(of: image), in: whole) == 0)
    }

    @Test(arguments: ["en"] + translations, [Sample.noUsage, .unavailable, .noData, .oldReading, .readingFromToday, .longCountdown])
    func textStaysClearOfTheRingInASmallCircle(language: String, sample: Sample) throws {
        let image = try render(sample.content(), language: language, side: 58)
        let whole = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        #expect(try ShareImageFixture.markedPixelCount(image, in: whole) > 100)
        #expect(try ShareImageFixture.markedPixelCount(try coveringTheInside(of: image), in: whole) == 0)
    }

    @Test func smallCircleShowsWhenAnOldReadingIsFrom() {
        let locale = Locale(identifier: "en_US")
        let noon = locale.displayCalendar().startOfDay(for: WidgetTestData.now).addingTimeInterval(12 * 3_600)
        let morning = noon.addingTimeInterval(-3 * 3_600)
        let time = morning.formatted(.display(locale: locale).hour().minute())
        #expect(WidgetCircle.oldReading(morning, at: noon, isSmall: true, locale: locale) == time)
        #expect(WidgetCircle.oldReading(morning, at: noon, isSmall: false, locale: locale) == nil)
        #expect(WidgetCircle.oldReading(nil, at: noon, isSmall: true, locale: locale) == nil)
        let yesterday = noon.addingTimeInterval(-86_400)
        #expect(WidgetCircle.oldReading(yesterday, at: noon, isSmall: true, locale: locale) == WidgetReadingDate.day(yesterday, locale: locale))
    }

    @Test(arguments: ["ar", "pt-BR"])
    func oldReadingDateIsShortWhereTheMonthNameIsTooWide(_ language: String) {
        let date = WidgetTestData.now
        let english = Locale(identifier: "en_US")
        let short = DisplayLocale.make(language: language, base: english)
        let components = english.displayCalendar().dateComponents([.day, .month], from: date)
        #expect(WidgetReadingDate.day(date, locale: short) == "\(components.day ?? 0)/\(components.month ?? 0)")
        #expect(WidgetReadingDate.day(date, locale: english) == date.formatted(.display(locale: english).month(.abbreviated).day()))
    }

    enum Sample {
        case noUsage, unavailable, noData, oldReading, readingFromToday, longCountdown

        @MainActor func content() throws -> WidgetContent {
            let now = WidgetTestData.now
            let reset = ISO8601DateFormatter().string(from: now.addingTimeInterval(86_340))
            return switch self {
            case .noUsage: try WidgetCircleTests.content(usage: "{}")
            case .unavailable: try WidgetCircleTests.content(usage: "{}", selected: ["gemini"])
            case .noData: WidgetContent(snapshot: nil, now: now)
            case .oldReading: try WidgetCircleTests.content(usage: #"{"primary":{"usedPercent":0}}"#, at: now.addingTimeInterval(-86_400))
            case .readingFromToday: try WidgetCircleTests.content(usage: #"{"primary":{"usedPercent":0}}"#, at: now.addingTimeInterval(-3 * 3_600))
            case .longCountdown: try WidgetCircleTests.content(usage: #"{"primary":{"usedPercent":0,"resetsAt":"\#(reset)"}}"#)
            }
        }
    }

    private static func content(usage: String, at date: Date = WidgetTestData.now, selected: [String] = []) throws -> WidgetContent {
        let json = Data(#"[{"provider":"claude","usage":\#(usage)}]"#.utf8)
        let snapshot = try UsageSnapshot(generatedAt: date, cliVersion: "test", macName: "Example", usageJSON: json)
        return WidgetContent(snapshot: snapshot, providerIdentifiers: selected, maximumProviderCount: 1, now: WidgetTestData.now)
    }

    private func coveringTheInside(of image: CGImage) throws -> CGImage {
        let whole = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        let context = try #require(CGContext(
            data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        let ring: CGFloat = 5 * 3
        context.draw(image, in: whole)
        context.setFillColor(gray: 1, alpha: 1)
        context.fillEllipse(in: whole.insetBy(dx: ring, dy: ring))
        return try #require(context.makeImage())
    }

    private func render(_ content: WidgetContent, language: String, side: CGFloat = 76) throws -> CGImage {
        let locale = DisplayLocale.make(language: language, base: Locale(identifier: "en_US"))
        let face = WidgetFace(entry: WidgetReadingEntry(date: WidgetTestData.now, content: content), family: .accessoryCircular)
            .frame(width: side, height: side)
            .background(.white)
            .displayEnvironment(locale: locale)
            .environment(\.colorScheme, .light)
        let renderer = ImageRenderer(content: face)
        renderer.scale = 3
        return try #require(renderer.cgImage)
    }
}
