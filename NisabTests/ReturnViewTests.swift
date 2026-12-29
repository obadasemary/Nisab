import Foundation
import NisabCore
import SwiftUI
import Testing
@testable import Nisab

@Suite @MainActor
struct ReturnViewTests {
    nonisolated private static let directory = ProcessInfo.processInfo.environment["NISAB_FOLLOW_SAMPLE_DIR"]
    private static let sizes: [DynamicTypeSize] = [.large, .xLarge, .xxLarge, .xxxLarge, .accessibility5]
    private static let sides: [(FollowCompactView.Side, Bool)] = [
        (.leading, false), (.trailing, false), (.leading, true), (.trailing, true), (.minimal, false), (.minimal, true)
    ]

    private static func item(_ provider: String = "claude") -> PlannedReturn {
        PlannedReturn(provider: provider, resetsAt: FollowSamples.evening)
    }

    private func model(isLate: Bool, _ locale: Locale = FollowSamples.english) -> ReturnModel {
        ReturnModel(Self.item(), isLate: isLate, locale: locale)
    }

    private func withoutMarks(_ text: String) -> String {
        String(text.unicodeScalars.filter { !["\u{200F}", "\u{2068}", "\u{2069}"].contains($0) }.map(Character.init))
    }

    @Test func onTimeItSaysCarefullyThatTheProviderShouldBeBack() {
        let model = model(isLate: false)
        let time = FollowSamples.clock(FollowSamples.evening)
        #expect(model.title == "Claude")
        #expect(model.status == "Should be back")
        #expect(model.time == time)
        #expect(model.spoken == "Claude, should be back, \(time)")
    }

    @Test func lateItSaysSinceWhen() {
        let model = model(isLate: true)
        let time = FollowSamples.clock(FollowSamples.evening)
        #expect(model.status == "Back since \(time)")
        #expect(model.time == nil)
        #expect(model.spoken == "Claude, Back since \(time)")
    }

    @Test func voiceOverReadsArabic() {
        let arabic = FollowSamples.locale("ar")
        let time = FollowSamples.clock(FollowSamples.evening, arabic)
        #expect(withoutMarks(model(isLate: false, arabic).spoken) == "Claude، يُفترض أنه عاد، \(time)")
        #expect(withoutMarks(model(isLate: true, arabic).spoken) == "Claude، عاد منذ \(time)")
    }

    @Test(arguments: FollowSamples.languages, [false, true])
    func fitsTheLockScreenAndTheExpandedIsland(_ language: String, _ isLate: Bool) {
        for provider in ["zai", "antigravity"] {
            for size in Self.sizes {
                for (lockScreenWidth, expandedWidth) in [(371.0, 335.0), (408, 372), (425, 338)] {
                    for (place, width, height) in [(FollowPlace.lockScreen, lockScreenWidth, 160.0), (.expanded, expandedWidth, 116)] {
                        let view = ReturnLockScreenView(item: Self.item(provider), isLate: isLate, place: place)
                        let result = FollowRendering.measure(view, width: width, locale: FollowSamples.locale(language), size: size)
                        #expect(result.size.height <= height, "\(provider), \(size), \(width) wide")
                        #expect(result.size.width <= width, "\(provider), \(size), \(width) wide")
                        #expect(result.texts == (isLate ? 2 : 3), "\(provider), \(size)")
                        #expect(result.cut == 0, "\(provider), \(size), \(width) wide: text is cut")
                    }
                }
            }
        }
    }

    @Test(arguments: FollowSamples.languages, [false, true])
    func compactFits(_ language: String, _ isLate: Bool) {
        for (side, isNarrow) in Self.sides {
            let view = ReturnCompactView(item: Self.item(), isLate: isLate, side: side, isNarrow: isNarrow)
            let result = FollowRendering.measure(view, width: 200, locale: FollowSamples.locale(language), size: .xxxLarge)
            let limit = isNarrow ? CGSize(width: 28, height: 28) : CGSize(width: side == .minimal ? 45 : 52.33, height: 36.67)
            #expect(result.size.width <= limit.width, "\(side), narrow \(isNarrow)")
            #expect(result.size.height <= limit.height, "\(side), narrow \(isNarrow)")
            #expect(result.cut == 0, "\(side), narrow \(isNarrow): text is cut")
            #expect(result.texts == (side == .trailing && !isNarrow ? 1 : 0))
            #expect(side == .trailing || result.size.width >= 16)
        }
    }

    @Test(arguments: ["en", "ar"])
    func compactViewsStayAwayFromTheIslandEdge(_ language: String) throws {
        for side in [FollowCompactView.Side.leading, .trailing] {
            let view = ReturnCompactView(item: Self.item(), isLate: false, side: side).modifier(FollowCompactMargin(side: side))
            let empty = try FollowRendering.emptyWidths(view, language: language)
            #expect((side == .leading ? empty.left : empty.right) >= FollowCompactMargin.width)
            #expect(language == "en" || (side == .leading ? empty.right : empty.left) >= FollowCompactMargin.width)
        }
    }

    @Test(arguments: [false, true])
    func theIslandCornersStayFree(_ isLate: Bool) throws {
        let view = ReturnLockScreenView(item: Self.item("antigravity"), isLate: isLate, place: .expanded).frame(width: 338)
        #expect(try FollowRendering.pixelsInBottomCorners(view, width: 338, size: 12) == 0)
        #expect(FollowRendering.measure(view, width: 338, locale: FollowSamples.english, size: .large).size.height > 20)
    }

    @Test func theDataStaysSmall() throws {
        let attributes = ReturnAttributes(provider: String(repeating: "é", count: 32), resetsAt: FollowSamples.evening, hasSound: true)
        let size = try JSONEncoder().encode(attributes).count + JSONEncoder().encode(ReturnAttributes.ContentState(isLate: true)).count
        #expect(size < 1_024)
    }

    @Test func itBecomesLateAfterFifteenMinutes() {
        #expect(ReturnAttributes.lateAfter == 900)
    }

    @Test(.enabled(if: directory != nil), arguments: FollowSamples.languages)
    func writesSamplesWhenAsked(_ language: String) throws {
        let directory = URL(fileURLWithPath: try #require(Self.directory), isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for scheme in [ColorScheme.light, .dark] {
            for (name, size) in [("large", DynamicTypeSize.large), ("xxxLarge", .xxxLarge)] {
                let page = VStack(spacing: 16) {
                    ForEach([false, true], id: \.self) { isLate in
                        ReturnLockScreenView(item: Self.item(), isLate: isLate)
                            .frame(width: 371)
                            .background(Color(uiColor: .secondarySystemBackground), in: .rect(cornerRadius: 24))
                        ReturnLockScreenView(item: Self.item("antigravity"), isLate: isLate, place: .expanded)
                            .padding(18)
                            .frame(width: 371)
                            .background(.black, in: .rect(cornerRadius: 40))
                            .environment(\.colorScheme, .dark)
                    }
                    HStack(spacing: 124) {
                        ReturnCompactView(item: Self.item(), isLate: false, side: .leading)
                        ReturnCompactView(item: Self.item(), isLate: false, side: .trailing)
                    }
                    .padding(.horizontal, 7)
                    .frame(height: 36.67)
                    .background(.black, in: .capsule)
                    .environment(\.colorScheme, .dark)
                    ReturnCompactView(item: Self.item(), isLate: false, side: .minimal)
                        .frame(width: 36.67, height: 36.67)
                        .background(.black, in: .circle)
                        .environment(\.colorScheme, .dark)
                }
                .padding(20)
                .background(Color(uiColor: .systemGray4))
                .displayEnvironment(locale: FollowSamples.locale(language))
                .environment(\.colorScheme, scheme)
                .dynamicTypeSize(size)
                let renderer = ImageRenderer(content: page)
                renderer.scale = 2
                let data = try #require(renderer.uiImage?.pngData())
                try data.write(to: directory.appending(path: "return-\(language)-\(scheme == .dark ? "dark" : "light")-\(name).png"))
            }
        }
    }
}
