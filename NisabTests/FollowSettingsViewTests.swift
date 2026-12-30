import Foundation
import NisabCore
import SwiftUI
import Testing
import UIKit
import UserNotifications
@testable import Nisab

@Suite(.serialized, .endsAHang) @MainActor
struct FollowSettingsViewTests {
    private nonisolated static let directory = ProcessInfo.processInfo.environment["NISAB_FOLLOW_SHEET_DIR"]
    private nonisolated static let language = DisplayLocale.current.language.languageCode?.identifier ?? "en"
    private static let providers = ["codex", "claude", "cursor", "gemini"]

    struct Sample: Sendable, CustomStringConvertible {
        let description: String
        var count = 1
        var following = FollowSettings()
        var status = UNAuthorizationStatus.authorized
        var size = DynamicTypeSize.large
    }

    private nonisolated static let samples = [
        Sample(description: "1-default"),
        Sample(description: "2-three-providers", count: 3),
        Sample(description: "3-live-activity", following: FollowSettings(announce: .liveActivity, oldReadingShows: .readingTime)),
        Sample(description: "4-live-activity-no-notifications", following: FollowSettings(announce: .liveActivity, timing: .everyReset), status: .denied),
        Sample(description: "5-largest-text", following: FollowSettings(announce: .liveActivity), size: .accessibility5),
    ]

    private static func screen(_ sample: Sample, language: String = "en") async throws -> FollowSheetScreen {
        try #require(ScreenElements.prepare())
        let screen = try await FollowSheetScreen(
            providers: providers, sample: .init(language: language, size: sample.size, moment: .following), count: sample.count,
            following: sample.following, status: sample.status
        )
        try await screen.scrollToTheEnd()
        return screen
    }

    @Test(arguments: [1, 2, 3])
    func theOldReadingChoiceNeedsExactlyOneProvider(_ count: Int) async throws {
        let screen = try await Self.screen(Sample(description: "\(count)", count: count))
        defer { screen.close() }
        #expect(try await screen.menu("followTiming").isEnabled)
        #expect(try await screen.menu("followOldReading").isEnabled == (count == 1))
    }

    @Test(arguments: ["en", "ar", "de"], [DynamicTypeSize.large, .accessibility5])
    func theLastSettingScrollsAboveTheActions(_ language: String, _ size: DynamicTypeSize) async throws {
        let screen = try await Self.screen(Sample(description: language, size: size), language: language)
        defer { screen.close() }
        let last = try #require(await screen.element("followOldReading")).accessibilityFrame
        for identifier in ["startFollowing", "stopFollowing"] {
            let action = try #require(await screen.element(identifier)).accessibilityFrame
            #expect(last.maxY <= action.minY, "\(identifier) covers the last setting")
        }
    }

    @Test(arguments: ["After the lowest alert level", "Nach der niedrigsten Warnstufe"])
    func aLongChoiceIsShownInFullInTheLargestText(_ choice: String) {
        let menu = FollowSettingMenu(
            title: Text(verbatim: "Announce"), options: [.init(value: 1, text: Text(verbatim: choice))], selection: .constant(1)
        )
        func height(_ view: some View) -> CGFloat {
            UIHostingController(rootView: view.dynamicTypeSize(.accessibility5)).sizeThatFits(in: CGSize(width: 330, height: CGFloat.infinity)).height
        }
        let value = height(Text(verbatim: choice))
        #expect(value > height(Text(verbatim: "Announce")) * 1.5)
        #expect(height(menu) >= height(Text(verbatim: "Announce")) + 8 + value)
    }

    @Test(.enabled(if: directory != nil), arguments: samples)
    func writesSamplesWhenAsked(_ sample: Sample) async throws {
        let directory = URL(fileURLWithPath: try #require(Self.directory), isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let screen = try await Self.screen(sample, language: Self.language)
        defer { screen.close() }
        for style in [UIUserInterfaceStyle.light, .dark] {
            let name = "\(Self.language)-settings-\(sample)-\(style == .dark ? "dark" : "light").png"
            try #require(try await screen.picture(style)).write(to: directory.appending(path: name))
        }
    }
}
