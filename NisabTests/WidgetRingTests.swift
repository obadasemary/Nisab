import CoreGraphics
import Foundation
import NisabCore
import SwiftUI
import Testing
import WidgetKit
@testable import Nisab

@Suite @MainActor
struct WidgetRingTests {
    private let english = FollowSamples.english

    @Test func aRingShowsTheFirstLimit() throws {
        let rings = try RingSamples.rings(["claude", "codex"])
        #expect(rings.map(\.title) == ["Claude", "Codex"])
        #expect(rings.map(\.fraction) == [0.62, 0.35])
        #expect(rings.map(\.percent) == ["62%", "35%"])
        #expect(rings.map(\.countdown) == ["2h 5m", "3h 10m"])
    }

    @Test func aMissingReadingIsNotZero() throws {
        let rings = try RingSamples.rings(["zero", "failed", "missing", "empty"], limit: 4)
        #expect(rings.map(\.fraction) == [0, nil, nil, nil])
        #expect(rings.map(\.percent) == ["0%", "–", "–", "–"])
        #expect(rings.map(\.countdown) == [nil, nil, nil, nil])
    }

    @Test func aUsedUpLimitFillsItsRingAndKeepsItsNumber() throws {
        let rings = try RingSamples.rings(["full", "over"])
        #expect(rings.map(\.fraction) == [1, 1])
        #expect(rings.map(\.percent) == ["100%", "104%"])
    }

    @Test func aPassedResetHasNoCountdown() throws {
        let content = try RingSamples.content(["claude", "codex"])
        let later = RingSamples.now.addingTimeInterval(7_460)
        #expect(content.providers.map { WidgetRing($0, at: later, locale: english).countdown } == [nil, "1h 5m"])
    }

    @Test func voiceOverReadsEachNameAndPercentage() throws {
        let content = try RingSamples.content(["claude", "zero", "failed", "missing"], limit: 4)
        let spoken = WidgetRing.spoken(content.providers, readingDate: nil, at: RingSamples.now, isHidden: false, locale: english)
        #expect(spoken == "Claude, Session 62% used, resets in 2h 5m, Zero, Session 0% used, Failed, Could not load usage, Missing, Unavailable")
    }

    @Test func voiceOverReadsTheTimeOfAnOldReadingOnce() throws {
        let content = try RingSamples.content(["claude", "codex"], isOld: true)
        let date = try #require(content.generatedAt)
        let spoken = WidgetRing.spoken(content.providers, readingDate: date, at: RingSamples.now, isHidden: false, locale: english)
        #expect(spoken.hasSuffix(", last reading \(WidgetReadingDate.formatted(date, relativeTo: RingSamples.now, locale: english))"))
        #expect(spoken.components(separatedBy: "last reading").count == 2)
    }

    @Test func voiceOverHidesTheNumbersOfAPrivateWidget() throws {
        let content = try RingSamples.content(["claude", "missing"])
        let spoken = WidgetRing.spoken(content.providers, readingDate: nil, at: RingSamples.now, isHidden: true, locale: english)
        #expect(spoken == "Claude, Usage hidden, Missing, Unavailable")
    }

    @Test(arguments: FollowSamples.languages)
    func voiceOverReadsEveryNameAndPercentageInEveryLanguage(_ language: String) throws {
        let locale = FollowSamples.locale(language)
        let content = try RingSamples.content(["claude", "codex", "cursor"], locale: locale)
        let spoken = WidgetRing.spoken(content.providers, readingDate: nil, at: RingSamples.now, isHidden: false, locale: locale)
        let parts = ["Claude", DisplayText.percent(62, locale: locale), "Codex", DisplayText.percent(35, locale: locale), "Cursor", DisplayText.percent(18, locale: locale)]
        var rest = spoken[...]
        for part in parts {
            let range = try #require(rest.range(of: part), "\(part) in \(spoken)")
            rest = rest[range.upperBound...]
        }
    }

    @Test func severalProvidersOpenTheLimitsAndOneOpensItsOwn() throws {
        #expect(WidgetFace.lockScreenLink(try RingSamples.content(["claude", "codex"]).providers) == WidgetLink.url())
        #expect(WidgetFace.lockScreenLink(try RingSamples.content(["claude"]).providers) == WidgetLink.url(provider: "claude"))
        #expect(WidgetFace.lockScreenLink([]) == WidgetLink.url())
    }
}

@Suite @MainActor
struct WidgetRingCircleTests {
    nonisolated static let sides: [CGFloat] = [76, 68, 58]

    @Test(arguments: FollowSamples.languages, sides)
    func eachRingStartsAtTheTopAndEndsAtItsPercentage(_ language: String, _ side: CGFloat) throws {
        let picture = try RingPicture(["claude", "codex", "cursor"], side: side, language: language)
        for (index, used) in [0.62, 0.35, 0.18].enumerated() {
            let (start, end, after) = (picture.light(index, at: 6), picture.light(index, at: used * 270 - 7), picture.light(index, at: used * 270 + 7))
            #expect(abs(start - end) < 12, "ring \(index)")
            #expect(after < start - 50, "ring \(index)")
            #expect(after > 20, "ring \(index)")
            #expect(picture.light(index, at: 315) < 8, "ring \(index)")
        }
    }

    @Test(arguments: [["claude", "codex"], ["claude", "codex", "cursor"]], sides)
    func theFirstProviderIsTheOuterAndBrightestRing(_ providers: [String], _ side: CGFloat) throws {
        let picture = try RingPicture(providers, side: side)
        let light = providers.indices.map { picture.light($0, at: 8) }
        for (outer, inner) in zip(light, light.dropFirst()) { #expect(outer - inner > 30) }
        #expect(light[0] > 245)
        #expect(try #require(light.last) - picture.light(0, at: 262) > 50)
    }

    @Test func aMissingReadingLooksUnlikeZero() throws {
        let zero = try RingPicture(["claude", "zero"]), missing = try RingPicture(["claude", "missing"])
        let angles = Array(stride(from: 4.0, through: 266, by: 1))
        #expect(angles.allSatisfy { zero.light(1, at: $0) > 20 })
        #expect(angles.count { missing.light(1, at: $0) < 8 } > 60)
        #expect(angles.count { missing.light(1, at: $0) > 20 } > 60)
    }

    @Test func aUsedUpRingReachesItsEnd() throws {
        #expect(try RingPicture(["full", "claude"]).light(0, at: 266) > 245)
    }

    @Test(arguments: [["claude", "codex"], ["claude", "codex", "cursor"]], sides)
    func anOldReadingIsDimmedAndMarkedInTheMiddle(_ providers: [String], _ side: CGFloat) throws {
        let fresh = try RingPicture(providers, side: side), old = try RingPicture(providers, side: side, isOld: true)
        #expect(fresh.middle == 0)
        #expect(old.middle > 100)
        #expect(old.light(0, at: 8) < fresh.light(0, at: 8) - 60)
        #expect(old.light(0, at: 8) > old.light(0, at: 262) + 40)
    }

    @Test func aPrivateWidgetDoesNotShowTheUsage() throws {
        let one = try RingPicture(["claude", "codex", "cursor"], isHidden: true), other = try RingPicture(["cursor", "zero", "full"], isHidden: true)
        #expect(one.data == other.data)
        #expect(one.light(0, at: 8) < 120)
    }

    @Test(arguments: [WidgetFamily.accessoryCircular, .accessoryRectangular])
    func themesDoNotChangeTheRings(_ family: WidgetFamily) throws {
        func picture(_ theme: Theme) throws -> Data {
            let content = try RingSamples.content(["claude", "codex", "cursor"])
            let size = family == .accessoryCircular ? CGSize(width: 76, height: 76) : CGSize(width: 172, height: 76)
            return try RingPicture.render(RingPicture.face(content, family: family, size: size, theme: theme), locale: FollowSamples.english).png
        }
        let classic = try picture(.classic)
        for theme in ThemeFixtures.shown { #expect(try picture(theme) == classic, "\(theme.id.rawValue)") }
    }
}

@Suite @MainActor
struct WidgetRingRowsTests {
    nonisolated static let sizes = [CGSize(width: 172, height: 76), CGSize(width: 160, height: 72), CGSize(width: 153, height: 68)]
    nonisolated static let textSizes = [DynamicTypeSize.xSmall, .large, .xxxLarge, .accessibility5]

    private func measured(_ content: WidgetContent, _ size: CGSize, _ text: DynamicTypeSize, _ locale: Locale) -> FollowRendering.Result {
        FollowRendering.measure(RingPicture.face(content, family: .accessoryRectangular, size: size), width: size.width, locale: locale, size: text)
    }

    @Test(arguments: FollowSamples.languages, textSizes)
    func namesAndNumbersFit(_ language: String, _ text: DynamicTypeSize) throws {
        let locale = FollowSamples.locale(language)
        for providers in [["claude", "codex", "cursor"], ["antigravity", "claude", "codex"], ["antigravity", "full", "missing"], ["antigravity", "elevenlabs"]] {
            for isOld in [false, true] {
                let content = try RingSamples.content(providers, isOld: isOld, locale: locale)
                for size in Self.sizes {
                    let result = measured(content, size, text, locale)
                    let place = "\(providers) \(size.width) \(isOld ? "old" : "")"
                    #expect(result.cut == 0, "\(place)")
                    #expect(result.texts == (providers.count == 2 || isOld ? providers.count * 2 + (isOld ? 1 : 2) : 6), "\(place)")
                }
            }
        }
    }

    @Test(arguments: FollowSamples.languages, textSizes)
    func everyLineStaysInsideTheWidget(_ language: String, _ text: DynamicTypeSize) throws {
        let locale = FollowSamples.locale(language)
        for (providers, isOld) in [(["claude", "codex"], false), (["claude", "codex"], true), (["antigravity", "full", "cursor"], false), (["antigravity", "full", "cursor"], true)] {
            for size in Self.sizes {
                let content = try RingSamples.content(providers, isOld: isOld, locale: locale)
                let frames = FollowRendering.textFrames(RingPicture.face(content, family: .accessoryRectangular, size: size), locale: locale, size: text)
                #expect(!frames.isEmpty)
                for frame in frames {
                    #expect(frame.minY >= -0.5 && frame.maxY <= size.height + 0.5 && frame.minX >= 0 && frame.maxX <= size.width, "\(frame) in \(size)")
                }
            }
        }
    }

    @Test(arguments: FollowSamples.languages)
    func onlyTheLongestNameIsCutAndItsNumberStays(_ language: String) throws {
        let locale = FollowSamples.locale(language)
        for providers in [["alibabatokenplan", "elevenlabs", "antigravity"], ["alibabatokenplan", "claude"]] {
            for size in Self.sizes {
                let result = measured(try RingSamples.content(providers, locale: locale), size, .large, locale)
                #expect(result.cut <= 1)
                #expect(result.texts == 6)
            }
        }
    }

    @Test func largerTextGrowsWhereThereIsRoom() throws {
        func height(_ text: DynamicTypeSize) throws -> CGFloat {
            let content = try RingSamples.content(["claude", "codex", "cursor"])
            let face = RingPicture.face(content, family: .accessoryRectangular, size: Self.sizes[0])
            return try #require(FollowRendering.textFrames(face, locale: FollowSamples.english, size: text).map(\.height).max())
        }
        #expect(try height(.accessibility5) > height(.large) + 1)
    }

    @Test(arguments: FollowSamples.languages)
    func theRingsAreOnTheReadingSide(_ language: String) throws {
        let locale = FollowSamples.locale(language)
        let content = try RingSamples.content(["claude", "codex", "cursor"], locale: locale)
        let frames = FollowRendering.textFrames(RingPicture.face(content, family: .accessoryRectangular, size: Self.sizes[0]), locale: locale, size: .large)
        let (left, right) = (try #require(frames.map(\.minX).min()), try #require(frames.map(\.maxX).max()))
        if language == "ar" { #expect(right < 172 - 52) } else { #expect(left > 52) }
    }

    @Test(arguments: [["claude", "codex"], ["claude", "codex", "cursor"]])
    func aPrivateWidgetShowsTheSameForAnyUsage(_ providers: [String]) throws {
        func picture(_ used: Double) throws -> Data {
            let content = try RingSamples.content(providers, used: used)
            return try RingPicture.render(
                RingPicture.face(content, family: .accessoryRectangular, size: Self.sizes[0], isHidden: true), locale: FollowSamples.english
            ).png
        }
        #expect(try picture(22) == picture(88))
    }
}

@MainActor
enum RingSamples {
    static let now = WidgetTestData.now
    private static let used: [String: Double] = [
        "claude": 62, "codex": 35, "cursor": 18, "antigravity": 81, "elevenlabs": 74, "alibabatokenplan": 100, "zero": 0, "full": 100, "over": 104
    ]
    private static let resets: [String: Double] = ["claude": 7_500, "codex": 11_400, "cursor": 14_700, "antigravity": 5_100, "elevenlabs": 86_340, "alibabatokenplan": 9_000]

    static func content(_ providers: [String], isOld: Bool = false, used: Double? = nil, limit: Int = 3, locale: Locale = FollowSamples.english) throws -> WidgetContent {
        let rows = providers.filter { $0 != "missing" }.map { id in
            if id == "failed" { return #"{"provider":"failed","error":"secret"}"# }
            guard let percent = used ?? Self.used[id] else { return #"{"provider":"\#(id)","usage":{}}"# }
            let reset = resets[id].map { #","resetsAt":"\#(now.addingTimeInterval($0).ISO8601Format())""# } ?? ""
            return #"{"provider":"\#(id)","usage":{"primary":{"usedPercent":\#(percent)\#(reset)},"secondary":{"usedPercent":41}}}"#
        }
        let date = isOld ? now.addingTimeInterval(-86_400) : now
        let snapshot = try UsageSnapshot(generatedAt: date, cliVersion: "", macName: "", usageJSON: Data("[\(rows.joined(separator: ","))]".utf8))
        return WidgetContent(snapshot: snapshot, providerIdentifiers: providers, maximumProviderCount: limit, now: now, locale: locale)
    }

    static func rings(_ providers: [String], limit: Int = 3) throws -> [WidgetRing] {
        try content(providers, limit: limit).providers.map { WidgetRing($0, at: now, locale: FollowSamples.english) }
    }
}

@MainActor
struct RingPicture {
    let data: Data
    private let bytes: [UInt8]
    private let width: Int
    private let side: CGFloat
    private let count: Int

    init(_ providers: [String], side: CGFloat = 76, language: String = "en", isOld: Bool = false, isHidden: Bool = false) throws {
        let locale = FollowSamples.locale(language)
        let content = try RingSamples.content(providers, isOld: isOld, locale: locale)
        let face = Self.face(content, family: .accessoryCircular, size: CGSize(width: side, height: side), isHidden: isHidden)
        let (image, png) = try Self.render(face, locale: locale)
        var bytes: [UInt8] = []
        _ = try FollowRendering.count(image) { _, _, pixel in
            bytes.append(pixel[0])
            return false
        }
        self.bytes = bytes
        data = png
        width = image.width
        self.side = side
        count = providers.count
    }

    static func face(
        _ content: WidgetContent, family: WidgetFamily, size: CGSize, theme: Theme = .classic, isHidden: Bool = false
    ) -> some View {
        WidgetFace(entry: WidgetReadingEntry(date: RingSamples.now, content: content), family: family)
            .redacted(reason: isHidden ? .privacy : [])
            .frame(width: size.width, height: size.height)
            .widgetTheme(theme, isAccessory: true)
            .environment(\.widgetRenderingMode, .vibrant)
    }

    static func render(_ view: some View, locale: Locale) throws -> (image: CGImage, png: Data) {
        let renderer = ImageRenderer(content: view.background(.black).displayEnvironment(locale: locale).environment(\.colorScheme, .dark))
        renderer.scale = 4
        return (try #require(renderer.cgImage), try #require(renderer.uiImage?.pngData()))
    }

    private var dial: CGFloat { side * 0.88 }

    func light(_ ring: Int, at degrees: Double) -> Int {
        let line = dial * (count > 2 ? 0.075 : 0.095), gap = dial * (count > 2 ? 0.05 : 0.065)
        let radius = dial / 2 - line / 2 - CGFloat(ring) * (line + gap), angle = degrees * .pi / 180
        return light(x: side / 2 + radius * sin(angle), y: side / 2 - radius * cos(angle))
    }

    var middle: Int {
        let reach = dial * 0.12
        return stride(from: -reach, through: reach, by: 0.25).reduce(0) { total, x in
            total + stride(from: -reach, through: reach, by: 0.25).count { light(x: side / 2 + x, y: side / 2 + $0) > 60 }
        }
    }

    private func light(x: CGFloat, y: CGFloat) -> Int { Int(bytes[Int(y * 4) * width + Int(x * 4)]) }
}
