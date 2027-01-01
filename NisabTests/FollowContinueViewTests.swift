import Foundation
import NisabCore
import SwiftUI
import Testing
import UIKit
@testable import Nisab

@Suite(.serialized) @MainActor
struct FollowContinueViewTests {
    typealias Kind = FollowSamples.Kind

    private nonisolated static let directory = ProcessInfo.processInfo.environment["NISAB_CONTINUE_SAMPLE_DIR"]
    private nonisolated static let widths = [343.0, 371, 408]
    private nonisolated static let layouts = FollowLook.Layout.allCases

    private func card(_ state: FollowState, isStale: Bool = false, offersContinue: Bool = true, place: FollowPlace = .lockScreen) -> FollowLockScreenView {
        FollowLockScreenView(state: state, isStale: isStale, isSample: false, place: place, offersContinue: offersContinue)
    }

    private func states(_ count: Int) -> [FollowState] {
        let kinds = [
            Array(repeating: Kind.current, count: count), Array(repeating: .old, count: count),
            Array([Kind.runOut, .weeklyUsedUp, .old, .current, .days].prefix(count))
        ]
        return kinds.flatMap { kinds in
            Self.layouts.flatMap { layout in
                [FollowSamples.Week.none, .current].map { week in
                    let state = FollowSamples.state(kinds, week: week)
                    return FollowState(rows: state.rows, preparedAt: state.preparedAt, look: FollowLook(layout: layout))
                }
            }
        }
    }

    private func sizes(_ count: Int) -> [DynamicTypeSize] { [.large, FollowLockScreenView.maximumTextSize(providers: count), .accessibility5] }

    @Test(arguments: FollowSamples.languages, 1...5)
    func theButtonCostsNoHeightAndCutsNoText(_ language: String, _ count: Int) {
        let locale = FollowSamples.locale(language)
        for (state, size) in states(count).flatMap({ state in sizes(count).map { (state, $0) } }) {
            for width in Self.widths {
                let with = FollowRendering.measure(card(state), width: width, locale: locale, size: size)
                let without = FollowRendering.measure(card(state, offersContinue: false), width: width, locale: locale, size: size)
                #expect(with.size.width <= max(width, without.size.width) && with.size.height <= 160, "\(size), \(width) wide: \(with), \(without)")
                #expect(with.size.height <= without.size.height + 0.5, "\(size), \(width) wide: \(with), \(without)")
                #expect(with.cut <= without.cut, "\(size), \(width) wide: \(with), \(without)")
            }
        }
    }

    @Test(arguments: ThemeFixtures.shown, FollowSamples.languages)
    func theButtonFitsEveryTheme(_ theme: Theme, _ language: String) {
        for count in 1...5 {
            for state in states(count).suffix(2) {
                for size in sizes(count) {
                    func measure(_ offersContinue: Bool) -> FollowRendering.Result {
                        let view = card(state, offersContinue: offersContinue).lockScreenText().environment(\.theme, theme)
                        return FollowRendering.measure(view, width: 371, locale: FollowSamples.locale(language), size: size)
                    }
                    let with = measure(true), without = measure(false)
                    #expect(with.size.width <= 371 && with.size.height <= 160, "\(count) at \(size): \(with)")
                    #expect(with.size.height <= without.size.height + 0.5 && with.cut <= without.cut, "\(count) at \(size): \(with), \(without)")
                }
            }
        }
    }

    @Test(arguments: FollowSamples.languages)
    func theWordIsShownAtTheUsualTextSize(_ language: String) {
        let locale = FollowSamples.locale(language)
        for count in 1...5 {
            let state = FollowSamples.state(Array(repeating: .current, count: count), week: .current)
            let with = FollowRendering.measure(card(state), width: 371, locale: locale, size: .large)
            let without = FollowRendering.measure(card(state, offersContinue: false), width: 371, locale: locale, size: .large)
            #expect(with.texts == without.texts + 1, "\(count): \(with), \(without)")
        }
    }

    @Test func theExpandedIslandHasNoButton() {
        for count in 1...5 {
            let state = FollowSamples.state(Array(repeating: .current, count: count), week: .current)
            let with = FollowRendering.measure(card(state, place: .expanded), width: 335, locale: FollowSamples.english, size: .large)
            let without = FollowRendering.measure(card(state, offersContinue: false, place: .expanded), width: 335, locale: FollowSamples.english, size: .large)
            #expect(with.texts == without.texts && with.size == without.size)
        }
    }

    @Test(arguments: [DynamicTypeSize.large, .xxxLarge])
    func voiceOverReadsBothButtons(_ size: DynamicTypeSize) async throws {
        try #require(ScreenElements.prepare())
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        let state = FollowSamples.state([.old, .current, .runOut], week: .current)
        window.rootViewController = UIHostingController(
            rootView: card(state).frame(width: 343).displayEnvironment(locale: FollowSamples.english).dynamicTypeSize(size)
        )
        window.makeKeyAndVisible()
        func buttons() -> [NSObject] {
            ScreenElements.all(in: window).filter { ["Continue Following", "Stop Following"].contains($0.accessibilityLabel ?? "") }
        }
        let end = ContinuousClock.now + .seconds(4)
        while buttons().count < 2, ContinuousClock.now < end { try await Task.sleep(for: .milliseconds(50)) }
        #expect(buttons().map(\.accessibilityLabel) == ["Continue Following", "Stop Following"])
        #expect(buttons().allSatisfy { $0.accessibilityTraits.contains(.button) })
        let frames = buttons().map(\.accessibilityFrame)
        #expect(frames.count == 2 && !frames[0].intersects(frames[1]))
    }

    @Test(.enabled(if: directory != nil), arguments: ["en", "ar", "de", "fr"], ["classic", "midnight", "sand", "paper"])
    func writesSamplesWhenAsked(_ language: String, _ name: String) throws {
        let directory = URL(fileURLWithPath: try #require(Self.directory), isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let theme = try #require(ThemeFixtures.named(name))
        for scheme in [ColorScheme.light, .dark] {
            for (label, size) in [("", DynamicTypeSize.large), ("-largest-text", .accessibility5)] {
                let page = VStack(spacing: 20) {
                    ForEach([1, 3, 5], id: \.self) { count in
                        let state = FollowSamples.state(Array([Kind.current, .current, .runOut, .current, .current].prefix(count)), now: .now, week: .current)
                        card(state).lockScreenText().frame(width: 371).modifier(LockScreenBackground())
                    }
                }
                .padding(20)
                .background(Color(uiColor: .systemGray4))
                .displayEnvironment(locale: FollowSamples.locale(language))
                .environment(\.theme, theme)
                .environment(\.colorScheme, scheme)
                .dynamicTypeSize(size)
                let renderer = ImageRenderer(content: page)
                renderer.scale = 3
                let file = "\(name)-\(language)-\(scheme == .dark ? "dark" : "light")\(label).png"
                try #require(renderer.uiImage?.pngData()).write(to: directory.appending(path: file))
            }
        }
    }
}
