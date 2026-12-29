import CloudKit
import NisabCore
import SwiftUI
import Testing
import UIKit
import UserNotifications
@testable import Nisab

@Suite(.serialized, .endsAHang) @MainActor
struct FollowSheetLayoutTests {
    private static let providers = ["codex", "claude", "cursor", "gemini", "antigravity", "copilot"]

    enum Moment: String, CaseIterable, Sendable {
        case start, following, failed

        var identifiers: [String] {
            switch self {
            case .start: ["startFollowing"]
            case .following: ["startFollowing", "stopFollowing"]
            case .failed: ["startFollowing", "followFailure"]
            }
        }
    }

    struct Case: Sendable, CustomStringConvertible {
        let language: String
        let size: DynamicTypeSize
        let moment: Moment
        var description: String { "\(language)-\(size)-\(moment)" }
    }

    private nonisolated static let cases = ["en", "ar", "de"].flatMap { language in
        [DynamicTypeSize.large, .accessibility5].flatMap { size in
            Moment.allCases.map { Case(language: language, size: size, moment: $0) }
        }
    }

    @Test(arguments: cases)
    func theActionsStayVisibleBesideTheList(_ sample: Case) async throws {
        try #require(ScreenElements.prepare())
        let screen = try await FollowSheetScreen(providers: Self.providers, sample: sample)
        defer { screen.close() }

        try await screen.reach(sample.moment)
        var frames: [String: CGRect] = [:]
        for identifier in sample.moment.identifiers {
            frames[identifier] = try #require(await screen.element(identifier), "\(identifier) is not on the screen").accessibilityFrame
        }
        let list = try #require(screen.list)
        let sheet = list.convert(list.bounds, to: nil)
        let visible = sheet.inset(by: list.adjustedContentInset)

        for (identifier, frame) in frames {
            #expect(sheet.contains(frame), "\(identifier) \(frame) is outside \(sheet)")
            #expect(frame.minY >= visible.maxY - 1, "\(identifier) \(frame) covers the list \(visible)")
        }
        #expect(visible.height >= sheet.height / 3, "The list has only \(visible.height) of \(sheet.height)")
    }

    private nonisolated static let directory = ProcessInfo.processInfo.environment["NISAB_FOLLOW_SHEET_DIR"]
    private nonisolated static let pictures = [DynamicTypeSize.large, .accessibility5].flatMap { size in
        Moment.allCases.map { Case(language: DisplayLocale.current.language.languageCode?.identifier ?? "en", size: size, moment: $0) }
    }

    @Test(.enabled(if: directory != nil), arguments: pictures)
    func writesFiveProvidersWhenAsked(_ sample: Case) async throws {
        let directory = URL(fileURLWithPath: try #require(Self.directory), isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try #require(ScreenElements.prepare())
        let screen = try await FollowSheetScreen(providers: Self.providers, sample: sample)
        defer { screen.close() }
        try await screen.reach(sample.moment)
        for style in [UIUserInterfaceStyle.light, .dark] {
            let name = "\(sample.language)-five-\(sample.moment)-\(sample.size)-\(style == .dark ? "dark" : "light").png"
            try #require(try await screen.picture(style)).write(to: directory.appending(path: name))
        }
    }
}

@MainActor
final class FollowSheetScreen {
    let rig: FollowRig
    private let window: UIWindow

    init(
        providers: [String], sample: FollowSheetLayoutTests.Case, count: Int = 5, following: FollowSettings = FollowSettings(),
        status: UNAuthorizationStatus = .authorized
    ) async throws {
        rig = try FollowRig()
        await rig.follow.change(following).value
        let chosen = Array(providers.prefix(count))
        try rig.publish(Dictionary(uniqueKeysWithValues: providers.map { ($0, 30.0) }))
        let settings = AlertSettings(disabledProviders: Array(chosen.prefix(2)), updatedAt: rig.now, quietHoursEnabled: true, quietTimeZone: "GMT")
        rig.alertStore.settingsRecordToReturn = CloudRecords.record(settings)
        let permission = NotificationPermission(client: FakeNotificationCenter(status: status)) { true }
        await permission.refresh()
        let start = await rig.follow.start(FollowChoice(chosen)) { [rig] in await rig.repository.newFollowReadings() }
        #expect(start == .started)
        if sample.moment != .following { await rig.follow.stop() }
        let mode = rig.mode(permission: permission)
        await mode.live.alerts.refresh()
        let sheet = FollowSheet(follow: rig.follow, providers: providers) { true }
            .dynamicTypeSize(sample.size)
            .environment(mode)
            .environment(mode.router)
            .environment(permission)
            .displayEnvironment(locale: DisplayLocale.make(language: sample.language, base: Locale(identifier: "en_US")))
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: Color.clear.sheet(isPresented: .constant(true)) { sheet })
        window.makeKeyAndVisible()
        try await Task.sleep(for: .seconds(1))
    }

    func reach(_ moment: FollowSheetLayoutTests.Moment) async throws {
        guard moment == .failed else { return }
        rig.cloud.failFetches(with: CKError(.networkUnavailable))
        let button = try #require(await element("startFollowing"), "The button is not on the screen")
        #expect(button.accessibilityActivate())
        _ = await element("followFailure")
        try await Task.sleep(for: .milliseconds(300))
    }

    func picture(_ style: UIUserInterfaceStyle) async throws -> Data? {
        window.overrideUserInterfaceStyle = style
        try await Task.sleep(for: .seconds(1))
        return UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }.pngData()
    }

    var list: UICollectionView? {
        ScreenElements.all(in: window).compactMap { $0 as? UICollectionView }.first
    }

    func scrollToTheEnd() async throws {
        let list = try #require(list)
        for _ in 0..<5 {
            let end = list.contentSize.height + list.adjustedContentInset.bottom - list.bounds.height
            list.setContentOffset(CGPoint(x: 0, y: max(end, -list.adjustedContentInset.top)), animated: false)
            try await Task.sleep(for: .milliseconds(100))
        }
    }

    func element(_ identifier: String) async -> NSObject? {
        let end = ContinuousClock.now + .seconds(3)
        while ContinuousClock.now < end {
            if let found = ScreenElements.first(identifier, in: window), !found.accessibilityFrame.isEmpty { return found }
            try? await Task.sleep(for: .milliseconds(50))
        }
        return nil
    }

    func menu(_ identifier: String) async throws -> UIControl {
        let row = try #require(await element(identifier), "\(identifier) is not on the screen").accessibilityFrame
        let controls = ScreenElements.all(in: window).compactMap { $0 as? UIControl }
        return try #require(controls.first { row.contains($0.convert(CGPoint(x: $0.bounds.midX, y: $0.bounds.midY), to: nil)) }, "\(identifier) has no menu")
    }

    func close() {
        window.isHidden = true
        window.windowScene = nil
    }
}
