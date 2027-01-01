import Foundation
import NisabCore
import SwiftUI
import Testing
import UIKit
import UniformTypeIdentifiers
@testable import Nisab

private final class ShareImageBundleToken {}

private struct StressProvider {
    let id: String
    let tokens: Int
    let cost: Double
    var models: [(name: String, cost: Double)] = []
}

@MainActor enum ShareImageFixture {
    static let now = Date(timeIntervalSince1970: 1_794_859_200)
    static let capture = Date(timeIntervalSince1970: 1_794_852_000)
    static let headerLeft = CGRect(x: 0, y: 0, width: 400, height: 90)
    static let headerRight = CGRect(x: 800, y: 0, width: 400, height: 90)
    static let utc = TimeZone(identifier: "UTC") ?? .gmt

    static func fixtureSnapshot(days: Int = 30) throws -> ShareSnapshot {
        let bundle = Bundle(for: ShareImageBundleToken.self)
        let costURL = try #require(bundle.url(forResource: "cost-synthetic-365", withExtension: "json"))
        let usageURL = try #require(bundle.url(forResource: "usage-2026-10-28", withExtension: "json"))
        let costs = try CodexBarCostDecoder.decode(Data(contentsOf: costURL))
        let histories = costs.filter { $0.provider != "pi" }.map { CostHistory(cost: $0, capturedAt: capture, timeZone: utc) }
        let usage = try UsageSnapshot(generatedAt: capture, cliVersion: "0.0.0", macName: "Example-Mac", usageJSON: Data(contentsOf: usageURL))
        return try #require(ShareSnapshot.make(snapshot: usage, histories: histories, now: now, days: days))
    }

    static let stressPlan = "Enterprise Premium Annual Seat Unlimited"
    static let stressModel = "openrouter/anthropic-claude-opus-5-5-extended-thinking-preview"

    static func stressUsage() throws -> UsageSnapshot {
        let identities: [(String, [String: String])] = [
            ("claude", ["accountEmail": "user@example.com", "accountOrganization": "Example Org", "loginMethod": Self.stressPlan]),
            ("codex", ["accountEmail": "user@example.com", "loginMethod": "plus"]),
            ("cursor", ["loginMethod": "Cursor Enterprise"])
        ]
        let elements = identities.map { ["provider": $0.0, "usage": ["identity": $0.1]] as [String: Any] }
        let json = try JSONSerialization.data(withJSONObject: elements)
        return try UsageSnapshot(generatedAt: capture, cliVersion: "0.0.0", macName: "Example-Mac", usageJSON: json)
    }

    static func stressSnapshot(locale: Locale = DisplayLocale.current) throws -> ShareSnapshot {
        let providers = [
            StressProvider(id: "claude", tokens: 7_200_000_000, cost: 41_250.75, models: [(Self.stressModel, 30_000), ("claude-opus-5-5", 11_250.75)]),
            StressProvider(id: "codex", tokens: 1_900_000_000, cost: 12_480.10, models: [("gpt-6.1-sol", 12_480.10)]),
            StressProvider(id: "openrouter-enterprise", tokens: 310_000_000, cost: 2_210.40),
            StressProvider(id: "cursor", tokens: 140_000_000, cost: 905.25),
            StressProvider(id: "gemini", tokens: 50_000_000, cost: 120.00),
            StressProvider(id: "mistral", tokens: 80_000_000, cost: 300.00)
        ]
        let entries = providers.map { provider in
            let models = provider.models
                .map { #"{"modelName":"\#($0.name)","cost":\#($0.cost),"totalTokens":1000}"# }
                .joined(separator: ",")
            return """
            {"provider":"\(provider.id)","source":"local","updatedAt":"2026-11-16T18:00:00Z","currencyCode":"\(provider.id == "mistral" ? "EUR" : "USD")","historyDays":365,
            "historyCoverageIsEstablished":true,"sessionTokens":0,"sessionCostUSD":0,"last30DaysTokens":\(provider.tokens),"last30DaysCostUSD":\(provider.cost),
            "daily":[{"date":"2026-11-16","totalCost":\(provider.cost),"totalTokens":\(provider.tokens),"modelBreakdowns":[\(models)]}]}
            """
        }
        let costs = try CodexBarCostDecoder.decode(Data("[\(entries.joined(separator: ","))]".utf8))
        let histories = costs.map { CostHistory(cost: $0, capturedAt: capture, timeZone: utc) }
        return try #require(ShareSnapshot.make(snapshot: try stressUsage(), histories: histories, now: now, locale: locale))
    }

    static func cornerPixel(_ image: CGImage) -> [UInt8] {
        var pixel = [UInt8](repeating: 0, count: 4)
        pixel.withUnsafeMutableBytes { buffer in
            let context = CGContext(
                data: buffer.baseAddress,
                width: 1,
                height: 1,
                bitsPerComponent: 8,
                bytesPerRow: 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
            context?.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        }
        return Array(pixel.prefix(3))
    }

    static func inkPixelCount(_ image: CGImage, in rect: CGRect, colorScheme: ColorScheme) throws -> Int {
        try pixelCount(image, in: rect) { rgb in
            colorScheme == .light ? rgb.allSatisfy { $0 <= 60 } : rgb.allSatisfy { $0 >= 200 }
        }
    }

    static func markedPixelCount(_ image: CGImage, in rect: CGRect) throws -> Int {
        try pixelCount(image, in: rect) { $0.contains { $0 <= 200 } }
    }

    static func brandMarkPixelCount(_ image: CGImage, in rect: CGRect) throws -> Int {
        let color = ProviderStyle.accent("claude").resolve(in: EnvironmentValues())
        let accent = [color.red, color.green, color.blue].map { Int(($0 * 255).rounded()) }
        return try pixelCount(image, in: rect) { rgb in
            zip(rgb, accent).allSatisfy { abs(Int($0) - $1) <= 6 }
        }
    }

    static func sampleMarkPixelCount(_ image: CGImage, in rect: CGRect) throws -> Int {
        try pixelCount(image, in: rect) { $0[0] >= 245 && (195...215).contains($0[1]) && $0[2] <= 30 }
    }

    private static func pixelCount(_ image: CGImage, in rect: CGRect, where matches: ([UInt8]) -> Bool) throws -> Int {
        let region = try #require(image.cropping(to: rect))
        let width = region.width
        let height = region.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        pixels.withUnsafeMutableBytes { buffer in
            let context = CGContext(
                data: buffer.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
            context?.draw(region, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        return stride(from: 0, to: pixels.count, by: 4).filter { matches(Array(pixels[$0..<$0 + 3])) }.count
    }
}

@Suite @MainActor struct ShareImageTests {
    private typealias Fixture = ShareImageFixture

    @Test(.comparesWithEnglish, arguments: [ColorScheme.light, .dark])
    func rendersTheHeroNumber(colorScheme: ColorScheme) throws {
        let image = try #require(ShareImage.render(try Fixture.fixtureSnapshot(), colorScheme: colorScheme)?.cgImage)
        let hero = CGRect(x: 60, y: 170, width: 340, height: 70)
        #expect(try Fixture.inkPixelCount(image, in: hero, colorScheme: colorScheme) > 2_000)
    }

    @Test(arguments: [ColorScheme.light, .dark])
    func rendersAt1200x630(colorScheme: ColorScheme) throws {
        let image = try #require(ShareImage.render(try Fixture.fixtureSnapshot(), colorScheme: colorScheme)?.cgImage)
        #expect(image.width == 1200)
        #expect(image.height == 630)
        let corner = Fixture.cornerPixel(image)
        if colorScheme == .light {
            #expect(corner.allSatisfy { $0 >= 250 })
        } else {
            #expect(corner.allSatisfy { $0 <= 40 })
        }
    }

    @Test(.comparesWithEnglish) func rendersTheStressCard() throws {
        let snapshot = try Fixture.stressSnapshot()
        #expect(snapshot.subscriptions.count == 6)
        #expect(snapshot.subscriptions.last?.detail == "Not in USD")
        #expect(snapshot.subscriptions.first?.plan == Fixture.stressPlan)
        #expect(Fixture.stressPlan.count == 40)
        #expect(snapshot.topModels.map(\.name) == [Fixture.stressModel, "gpt-6.1-sol", "claude-opus-5-5"])
        #expect(!snapshot.hasHiddenModels)
        let image = try #require(ShareImage.render(snapshot, colorScheme: .light)?.cgImage)
        #expect(image.width == 1200)
        #expect(image.height == 630)
    }

    @Test(.comparesWithEnglish) func stressCardKeepsFourRowsMoreLineAndFooter() throws {
        let image = try #require(ShareImage.render(try Fixture.stressSnapshot(), colorScheme: .light)?.cgImage)
        let fourthRow = CGRect(x: 52, y: 482, width: 520, height: 24)
        let moreLine = CGRect(x: 52, y: 518, width: 150, height: 22)
        let besideMoreLine = CGRect(x: 140, y: 512, width: 432, height: 34)
        let belowMoreLine = CGRect(x: 52, y: 546, width: 520, height: 24)
        let footerLeft = CGRect(x: 52, y: 576, width: 340, height: 24)
        let footerRight = CGRect(x: 920, y: 576, width: 230, height: 24)
        #expect(try Fixture.markedPixelCount(image, in: fourthRow) > 200)
        #expect(try Fixture.markedPixelCount(image, in: moreLine) > 40)
        #expect(try Fixture.markedPixelCount(image, in: besideMoreLine) == 0)
        #expect(try Fixture.markedPixelCount(image, in: belowMoreLine) == 0)
        #expect(try Fixture.markedPixelCount(image, in: footerLeft) > 100)
        #expect(try Fixture.markedPixelCount(image, in: footerRight) > 100)
    }

    @Test func englishShareImageIsLeftToRight() throws {
        let english = Locale(identifier: "en_US")
        let image = try #require(ShareImage.render(try Fixture.stressSnapshot(), colorScheme: .light, locale: english)?.cgImage)
        #expect(try Fixture.brandMarkPixelCount(image, in: Fixture.headerLeft) > 200)
        #expect(try Fixture.brandMarkPixelCount(image, in: Fixture.headerRight) == 0)
    }

    @Test(.comparesWithEnglish, arguments: [ColorScheme.light, .dark])
    func marksSampleData(colorScheme: ColorScheme) throws {
        let snapshot = try Fixture.fixtureSnapshot()
        let sample = try #require(ShareImage.render(snapshot, colorScheme: colorScheme, isSample: true)?.cgImage)
        let real = try #require(ShareImage.render(snapshot, colorScheme: colorScheme)?.cgImage)
        let whole = CGRect(origin: .zero, size: ShareCardView.size)
        #expect(try Fixture.sampleMarkPixelCount(sample, in: Fixture.headerRight) > 3_000)
        #expect(try Fixture.sampleMarkPixelCount(real, in: whole) == 0)
    }

    @Test(.comparesWithEnglish) func exportsTheSampleMark() throws {
        let data = try ShareImage(snapshot: try Fixture.fixtureSnapshot(), colorScheme: .light, isSample: true).pngData()
        let image = try #require(UIImage(data: data)?.cgImage)
        #expect(try Fixture.sampleMarkPixelCount(image, in: Fixture.headerRight) > 3_000)
    }

    @Test func exportsPNG() throws {
        let data = try ShareImage(snapshot: try Fixture.fixtureSnapshot(), colorScheme: .light).pngData()
        #expect(Array(data.prefix(4)) == [0x89, 0x50, 0x4E, 0x47])
        let image = try #require(UIImage(data: data))
        #expect(image.size == CGSize(width: 1200, height: 630))
        #expect(image.scale == 1)
    }

    @Test func exportsThroughTransferable() async throws {
        let data = try await ShareImage(snapshot: try Fixture.fixtureSnapshot(), colorScheme: .dark).exported(as: .png)
        let image = try #require(UIImage(data: data))
        #expect(image.size == CGSize(width: 1200, height: 630))
    }

    @Test(arguments: [("tr", "SON 30 GÜN, ILIK EKİM"), ("en", "SON 30 GÜN, ILIK EKIM")])
    func capitalsFollowTheLanguage(_ language: String, _ expected: String) {
        let locale = DisplayLocale.make(language: language, base: Locale(identifier: "en_US"))
        #expect(ShareCardView.capitals("Son 30 gün, ılık Ekim", locale: locale) == expected)
    }

    @Test func germanCapitalsKeepUmlauts() {
        let locale = DisplayLocale.make(language: "de", base: Locale(identifier: "en_US"))
        #expect(ShareCardView.capitals("Seit 3. März, größer", locale: locale) == "SEIT 3. MÄRZ, GRÖSSER")
    }

    @Test func portugueseCapitalsKeepAccents() {
        let locale = DisplayLocale.make(language: "pt-BR", base: Locale(identifier: "en_US"))
        #expect(ShareCardView.capitals("Últimos 30 dias, março", locale: locale) == "ÚLTIMOS 30 DIAS, MARÇO")
    }

    @Test(arguments: ["en", "ja", "zh-Hans"])
    func everyLineStaysInsideTheMargins(_ language: String) throws {
        let locale = DisplayLocale.make(language: language, base: Locale(identifier: "en_US"))
        let snapshot = try Fixture.stressSnapshot(locale: locale)
        let image = try #require(ShareImage.render(snapshot, colorScheme: .light, locale: locale, isSample: true)?.cgImage)
        #expect(try Fixture.markedPixelCount(image, in: CGRect(x: 52, y: 570, width: 1096, height: 36)) > 200)
        for margin in [
            CGRect(x: 0, y: 0, width: 1200, height: 24), CGRect(x: 0, y: 606, width: 1200, height: 24),
            CGRect(x: 0, y: 0, width: 44, height: 630), CGRect(x: 1156, y: 0, width: 44, height: 630),
        ] {
            #expect(try Fixture.markedPixelCount(image, in: margin) == 0)
        }
    }

    @Test func missingImageThrows() {
        #expect(throws: ShareImageError.renderFailed) { try ShareImage.pngData(from: nil) }
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["NISAB_SHARE_SAMPLE_DIR"] != nil))
    func writesSampleWhenAsked() throws {
        let path = try #require(ProcessInfo.processInfo.environment["NISAB_SHARE_SAMPLE_DIR"])
        let directory = URL(fileURLWithPath: path, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let fixture = try Fixture.fixtureSnapshot()
        let samples = [
            ("share-light.png", fixture, ColorScheme.light),
            ("share-dark.png", fixture, .dark),
            ("share-stress.png", try Fixture.stressSnapshot(), .light)
        ]
        for (name, snapshot, scheme) in samples {
            let url = directory.appendingPathComponent(name)
            try ShareImage(snapshot: snapshot, colorScheme: scheme).pngData().write(to: url)
            #expect(FileManager.default.fileExists(atPath: url.path))
        }
        let session = try AppSession.demo(now: Fixture.now)
        for (name, scheme) in [("share-sample-light.png", ColorScheme.light), ("share-sample-dark.png", .dark)] {
            let image = try #require(ShareToolbarButton.shareImage(session: session, date: Fixture.now, range: .month, colorScheme: scheme))
            try image.pngData().write(to: directory.appendingPathComponent(name))
        }
    }

    private func rangeSnapshot(range: CostRange) throws -> ShareSnapshot {
        let keys = CostCalendar(timeZone: Fixture.utc).dayKeys(endingAt: "2026-11-16", count: 181)
        let rows = keys.map {
            CostDay(date: $0, totalTokens: 100_000, totalCost: 2,
                    modelBreakdowns: [ModelCost(modelName: "claude-opus-5-5", cost: 2, totalTokens: 100_000)])
        }
        let cost = ProviderCost(provider: "claude", daily: rows)
        let history = CostHistory(cost: cost, capturedAt: Fixture.capture, timeZone: Fixture.utc)
        return try #require(ShareSnapshot.make(snapshot: nil, histories: [history], now: Fixture.now, range: range))
    }

    @Test(.comparesWithEnglish) func writesRangeSamples() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("Nisab-share-ranges", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for range in CostRange.allCases {
            let snapshot = try rangeSnapshot(range: range)
            #expect(snapshot.rangeText == range.label())
            let data = try ShareImage(snapshot: snapshot, colorScheme: .light).pngData()
            let image = try #require(UIImage(data: data))
            #expect(image.size == ShareCardView.size)
            try data.write(to: directory.appendingPathComponent("share-\(range.days).png"))
        }
        let cost = ProviderCost(provider: "claude", daily: [CostDay(date: "2026-11-16", totalTokens: 100, totalCost: 2)])
        let history = CostHistory(cost: cost, capturedAt: Fixture.capture, timeZone: Fixture.utc)
        let short = try #require(ShareSnapshot.make(snapshot: nil, histories: [history], now: Fixture.now, days: 90))
        #expect(short.rangeText == "Since Nov 16")
        let data = try ShareImage(snapshot: short, colorScheme: .light).pngData()
        #expect(try #require(UIImage(data: data)).size == ShareCardView.size)
        try data.write(to: directory.appendingPathComponent("share-short-history.png"))
    }

}
