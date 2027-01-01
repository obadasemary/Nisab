import NisabCore
import SwiftUI
import Testing
import UIKit
@testable import Nisab

@Suite @MainActor
struct FollowViewTests {
    typealias Kind = FollowSamples.Kind

    struct Case: Sendable, CustomTestStringConvertible {
        let kinds: [Kind]
        var testDescription: String { kinds.map(\.rawValue).joined(separator: " ") }

        static let all: [Self] = (1...5).flatMap { count in
            Kind.allCases.map { Self(kinds: Array(repeating: $0, count: count)) } + [
                Self(kinds: Array([.runOut, .current, .resetPassed, .days, .weeklyUsedUp].prefix(count)))
            ]
        }
    }

    private static let sizes: [DynamicTypeSize] = [.large, .xLarge, .xxLarge, .xxxLarge]

    private func lockScreen(_ state: FollowState, isStale: Bool = false, place: FollowPlace = .lockScreen) -> some View {
        FollowLockScreenView(state: state, isStale: isStale, isSample: false, place: place)
    }

    private func check(_ view: some View, width: CGFloat, height: CGFloat, _ language: String, _ size: DynamicTypeSize, _ note: String) {
        let result = FollowRendering.measure(view, width: width, locale: FollowSamples.locale(language), size: size)
        #expect(result.size.height <= height, "\(note), \(language), \(size), \(width) wide")
        #expect(result.size.width <= width, "\(note), \(language), \(size), \(width) wide")
        #expect(result.texts > 0, "\(note), \(language), \(size)")
        #expect(result.cut == 0, "\(note), \(language), \(size), \(width) wide: text is cut")
    }

    @Test(arguments: FollowSamples.languages, Case.all)
    func fitsTheLockScreen(_ language: String, _ item: Case) {
        let state = FollowSamples.state(item.kinds)
        for size in Self.sizes where size <= FollowLockScreenView.maximumTextSize(providers: item.kinds.count) {
            check(lockScreen(state), width: 371, height: 160, language, size, item.testDescription)
        }
    }

    @Test(arguments: FollowSamples.languages, Case.all)
    func expandedFits(_ language: String, _ item: Case) {
        let state = FollowSamples.state(item.kinds)
        for size in Self.sizes where size <= FollowLockScreenView.maximumTextSize(providers: item.kinds.count) {
            check(lockScreen(state, place: .expanded), width: 335, height: item.kinds.count > 3 ? 100 : 116, language, size, item.testDescription)
        }
    }

    @Test(arguments: FollowSamples.languages, 1...5)
    func widerScreensAndLargerTextFit(_ language: String, _ count: Int) {
        let state = FollowSamples.state(Array([.runOut, .current, .resetPassed, .days, .weeklyUsedUp].prefix(count)))
        for size in [DynamicTypeSize.large, .xxxLarge, .accessibility5] {
            for (lockScreenWidth, expandedWidth) in [(371.0, 335.0), (408, 372), (425, 338)] {
                check(lockScreen(state), width: lockScreenWidth, height: 160, language, size, "\(count) providers")
                check(lockScreen(state, place: .expanded), width: expandedWidth, height: count > 3 ? 100 : 116, language, size, "\(count) providers")
            }
        }
    }

    @Test(arguments: FollowSamples.languages, [false, true])
    func fitsBesideTheSensor(_ language: String, isStale: Bool) {
        let today = FollowSamples.state(Array(repeating: .old, count: 5))
        let yesterday = FollowState(
            rows: today.rows, preparedAt: today.preparedAt.addingTimeInterval(7_200)
        )
        for size in Self.sizes {
            for state in [today, yesterday] {
                check(FollowReadingTime(state: state, isStale: isStale), width: 100, height: 20, language, size, "reading time")
            }
            check(FollowStopButton(isSample: false, isBesideSensor: true), width: 100, height: 24, language, size, "Stop")
        }
    }

    @Test(arguments: FollowSamples.languages, [Kind.current, .runOut])
    func paceLineFits(_ language: String, _ kind: Kind) {
        for seconds in [60.0, 3_000] {
            let state = FollowSamples.state(FollowSamples.row(kind, provider: "antigravity", runsOutIn: seconds))
            for size in Self.sizes {
                check(lockScreen(state), width: 371, height: 160, language, size, "pace")
                check(lockScreen(state, place: .expanded), width: 335, height: 116, language, size, "pace")
            }
        }
    }

    @Test(arguments: FollowSamples.languages, Case.all)
    func compactFits(_ language: String, _ item: Case) {
        for shows in [OldReadingShows.resetTimer, .readingTime] {
            let state = FollowSamples.state(item.kinds, shows: shows)
            for isStale in [false, true] {
                for (side, isNarrow) in [(FollowCompactView.Side.leading, false), (.trailing, false), (.leading, true), (.trailing, true), (.minimal, false), (.minimal, true)] {
                    let view = FollowCompactView(state: state, isStale: isStale, side: side, isNarrow: isNarrow)
                    let result = FollowRendering.measure(view, width: 200, locale: FollowSamples.locale(language), size: .xxxLarge)
                    let limit = isNarrow ? CGSize(width: 28, height: 28) : CGSize(width: side == .minimal ? 45 : 52.33, height: 36.67)
                    #expect(result.size.width <= limit.width, "\(side), narrow \(isNarrow), stale \(isStale)")
                    #expect(result.size.height <= limit.height, "\(side), narrow \(isNarrow), stale \(isStale)")
                    #expect(result.cut == 0, "\(side), narrow \(isNarrow), stale \(isStale): text is cut")
                    #expect(side == .trailing || result.size.width >= 16)
                }
            }
        }
    }

    @Test(arguments: [(1, DynamicTypeSize.xxxLarge), (2, .xxxLarge), (3, .xxxLarge), (4, .xxLarge), (5, .xLarge)])
    func textStopsGrowingWhereItStillFits(_ count: Int, _ size: DynamicTypeSize) {
        #expect(FollowLockScreenView.maximumTextSize(providers: count) == size)
    }

    @Test(arguments: 1...3)
    func upToThreeProvidersKeepTheirBars(_ count: Int) throws {
        let state = FollowSamples.state(Array(repeating: .current, count: count))
        let full = FollowSamples.state(state.rows, used: 90)
        for place in [FollowPlace.lockScreen, .expanded] {
            let width = place == .lockScreen ? 371.0 : 338
            let low = try FollowRendering.colored(lockScreen(state, place: place), width: width)
            let high = try FollowRendering.colored(lockScreen(full, place: place), width: width)
            #expect(low > 1_000 * count)
            #expect(high > low)
        }
    }

    @Test(arguments: [11.0, 12, 13, 15, 19])
    func theWidestTimesAreNotCut(_ size: Double) {
        for weight in [Font.Weight.regular, .semibold] {
            for (hours, minutes, seconds) in [(4, 44, 44), (8, 48, 48), (14, 44, 44), (18, 48, 48), (20, 40, 40)] {
                let now = Date.now
                let end = now.addingTimeInterval(Double(hours * 3_600 + minutes * 60 + seconds) + 0.5)
                let timer = FollowTimer(range: now...end).font(.system(size: size, weight: weight)).fixedSize()
                let result = FollowRendering.measure(timer, width: 200, locale: FollowSamples.english, size: .large)
                #expect(result.texts > 0)
                #expect(result.cut == 0, "\(hours):\(minutes):\(seconds), \(size)")
            }
        }
    }

    @Test func onlyTheVisibleTimeOfARowIsLive() {
        let start = FollowSamples.evening
        let hour = 3_600.0
        func widest(_ seconds: TimeInterval) -> Text {
            FollowRowView.widest(.timer(start...start.addingTimeInterval(seconds)), locale: FollowSamples.english)
        }
        #expect(widest(9.9 * hour) == Text(verbatim: "0:00:00").monospacedDigit())
        #expect(widest(10 * hour) == Text(verbatim: "00:00:00").monospacedDigit())
        #expect(widest(hour) != Text(timerInterval: start...start.addingTimeInterval(hour), countsDown: true))
    }

    @Test(arguments: [4, 5])
    func aShortRowWaitingForAReadingHasNoDash(_ count: Int) {
        let state = FollowSamples.state(Array(repeating: .resetPassed, count: count))
        let result = FollowRendering.measure(lockScreen(state), width: 371, locale: FollowSamples.english, size: .large)
        #expect(result.texts == 2 * count + 2)
    }

    @Test(arguments: ["en", "ar"], [1, 2, 3])
    func compactViewsStayAwayFromTheIslandEdge(_ language: String, _ count: Int) throws {
        let state = FollowSamples.state(Array(repeating: .old, count: count))
        for side in [FollowCompactView.Side.leading, .trailing] {
            let view = FollowCompactView(state: state, isStale: false, side: side).modifier(FollowCompactMargin(side: side))
            let empty = try FollowRendering.emptyWidths(view, language: language)
            #expect((side == .leading ? empty.left : empty.right) >= FollowCompactMargin.width)
            #expect(language == "en" || (side == .leading ? empty.right : empty.left) >= FollowCompactMargin.width)
        }
    }

    @Test(arguments: [[Kind.current], [.runOut, .current], [.runOut, .days, .current], [.current, .old, .runOut, .old], [.current, .old, .runOut, .days, .old]])
    func theIslandCornersStayFree(_ kinds: [Kind]) throws {
        let view = lockScreen(FollowSamples.state(kinds), place: .expanded).frame(width: 338)
        #expect(try FollowRendering.pixelsInBottomCorners(view, width: 338, size: 12) == 0)
    }

    @Test func aUsedUpProviderBesideTwoOthersKeepsItsBar() throws {
        for (place, width) in [(FollowPlace.lockScreen, 371.0), (.expanded, 338)] {
            let alone = try FollowRendering.colored(lockScreen(FollowSamples.state([.runOut]), place: place), width: width)
            let among = try FollowRendering.colored(lockScreen(FollowSamples.state([.runOut, .current, .days]), place: place), width: width)
            #expect(alone > 1_000)
            #expect(Double(among) > 0.8 * Double(alone))
        }
    }

    @Test func runOutBarAndRingBothStayBright() throws {
        let fresh = FollowSamples.state([.runOut])
        let old = FollowState(
            rows: [FollowRow(
                provider: "antigravity", usedPercent: 100, resetsAt: fresh.rows[0].resetsAt, isSession: true,
                observedAt: fresh.rows[0].observedAt.addingTimeInterval(-3_600)
            )],
            preparedAt: fresh.preparedAt
        )
        let bar = try FollowRendering.colored(lockScreen(fresh), width: 371)
        #expect(bar > 1_000)
        #expect(try FollowRendering.colored(lockScreen(old), width: 371) == bar)
        let ring = try FollowRendering.colored(FollowCompactView(state: fresh, isStale: false, side: .minimal), width: 45)
        #expect(ring > 100)
        #expect(try FollowRendering.colored(FollowCompactView(state: old, isStale: false, side: .minimal), width: 45) == ring)
    }

    @Test func anOldBarAndRingAreBothDimmed() throws {
        let state = FollowSamples.state([.current])
        for isStale in [false, true] {
            let bar = try FollowRendering.colored(lockScreen(state, isStale: isStale), width: 371)
            let ring = try FollowRendering.colored(FollowCompactView(state: state, isStale: isStale, side: .minimal), width: 45)
            #expect((bar > 0) == !isStale)
            #expect((ring > 0) == !isStale)
        }
    }

    @Test func privacyHidesThePercentage() throws {
        func pictures(_ state: FollowState) throws -> [Data] {
            let views: [AnyView] = [AnyView(lockScreen(state)), AnyView(lockScreen(state, place: .expanded))]
                + [FollowCompactView.Side.leading, .trailing, .minimal].map { AnyView(FollowCompactView(state: state, isStale: false, side: $0)) }
            return try views.map { try FollowRendering.picture($0.redacted(reason: .privacy), width: 371) }
        }
        for count in [1, 2, 3, 5] {
            let state = FollowSamples.state(Array(repeating: .current, count: count))
            #expect(try pictures(state) == pictures(FollowSamples.state(state.rows, used: 7)))
            #expect(try pictures(state) == pictures(FollowSamples.state(state.rows, used: 100)))
        }
    }

    @Test func theFourthAndFifthDoNotChangeTheIsland() throws {
        let three = FollowSamples.state([.current, .current, .current])
        let five = FollowSamples.state([.current, .current, .current, .runOut, .current])
        for side in [FollowCompactView.Side.leading, .trailing, .minimal] {
            let pictures = try [three, five].map { try FollowRendering.picture(FollowCompactView(state: $0, isStale: false, side: side), width: 52) }
            #expect(pictures[0] == pictures[1])
        }
    }
}

extension FollowSamples {
    static func state(_ rows: [FollowRow], used: Double) -> FollowState {
        FollowState(
            rows: rows.map {
                FollowRow(provider: $0.provider, usedPercent: used, resetsAt: $0.resetsAt, isSession: $0.isSession, observedAt: $0.observedAt)
            },
            preparedAt: evening
        )
    }
}

@MainActor
enum FollowRendering {
    struct Result {
        var size = CGSize.zero
        var texts = 0
        var cut = 0
    }

    private final class Box {
        var result = Result()
    }

    static func measure(_ view: some View, width: CGFloat, locale: Locale, size: DynamicTypeSize) -> Result {
        let box = Box()
        let content = view
            .onPreferenceChange(Text.LayoutKey.self) { layouts in
                MainActor.assumeIsolated {
                    box.result.texts = layouts.count
                    box.result.cut = layouts.count { $0.layout.isTruncated }
                }
            }
            .displayEnvironment(locale: locale)
            .dynamicTypeSize(size)
        let renderer = ImageRenderer(content: content)
        renderer.proposedSize = ProposedViewSize(width: width, height: nil)
        renderer.scale = 3
        renderer.render { size, _ in
            box.result.size = CGSize(width: (size.width * 100).rounded() / 100, height: (size.height * 100).rounded() / 100)
        }
        return box.result
    }

    private final class Frames {
        var all: [CGRect] = []

        func keep(_ frames: [CGRect]) -> Color {
            all = frames
            return .clear
        }
    }

    static func textFrames(_ view: some View, locale: Locale, size: DynamicTypeSize) -> [CGRect] {
        let frames = Frames()
        let content = view
            .overlayPreferenceValue(Text.LayoutKey.self) { layouts in
                GeometryReader { geometry in
                    frames.keep(layouts.flatMap { item in
                        let origin = geometry[item.origin]
                        return item.layout.map { $0.typographicBounds.rect.offsetBy(dx: origin.x, dy: origin.y) }
                    })
                }
            }
            .displayEnvironment(locale: locale)
            .dynamicTypeSize(size)
        let renderer = ImageRenderer(content: content)
        renderer.proposedSize = ProposedViewSize(width: FollowPreview.width, height: nil)
        _ = renderer.cgImage
        return frames.all.map { frame in
            func rounded(_ value: CGFloat) -> CGFloat { (value * 10).rounded() / 10 }
            return CGRect(x: rounded(frame.minX), y: rounded(frame.minY), width: rounded(frame.width), height: rounded(frame.height))
        }
    }

    static func picture(_ view: some View, width: CGFloat) throws -> Data {
        try #require(renderer(view, width: width).uiImage?.pngData())
    }

    static func colored(_ view: some View, width: CGFloat) throws -> Int {
        let image = try #require(renderer(view.background(.black).environment(\.colorScheme, .dark), width: width).cgImage)
        let accent = [0xE0, 0xAC, 0x3F]
        return try count(image) { _, _, pixel in (0..<3).allSatisfy { abs(Int(pixel[$0]) - accent[$0]) < 24 } }
    }

    static func pixelsInBottomCorners(_ view: some View, width: CGFloat, size: CGFloat) throws -> Int {
        let renderer = renderer(view, width: width)
        let image = try #require(renderer.cgImage)
        let limit = Int(size * renderer.scale)
        return try count(image) { x, y, pixel in
            min(x, image.width - 1 - x) + image.height - 1 - y < limit && pixel[3] > 8
        }
    }

    static func emptyWidths(_ view: some View, language: String) throws -> (left: CGFloat, right: CGFloat) {
        let renderer = renderer(view, width: nil, locale: FollowSamples.locale(language))
        let image = try #require(renderer.cgImage)
        var columns = Set<Int>()
        _ = try count(image) { x, _, pixel in
            if pixel[3] > 8 { columns.insert(x) }
            return false
        }
        let first = try #require(columns.min()), last = try #require(columns.max())
        return (CGFloat(first) / renderer.scale, CGFloat(image.width - 1 - last) / renderer.scale)
    }

    static func count(_ image: CGImage, where matches: (Int, Int, UnsafePointer<UInt8>) -> Bool) throws -> Int {
        let context = try #require(CGContext(
            data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let pixels = try #require(context.data).bindMemory(to: UInt8.self, capacity: image.width * image.height * 4)
        return (0..<image.width * image.height).count { matches($0 % image.width, $0 / image.width, pixels + $0 * 4) }
    }

    private static func renderer(_ view: some View, width: CGFloat?, locale: Locale = FollowSamples.english) -> ImageRenderer<some View> {
        let renderer = ImageRenderer(content: view.displayEnvironment(locale: locale).dynamicTypeSize(.large))
        renderer.proposedSize = ProposedViewSize(width: width, height: nil)
        renderer.scale = 3
        return renderer
    }
}
