import Foundation
import NisabCore
import SwiftUI
import Testing
import UIKit
import UserNotifications
@testable import Nisab

@Suite(.serialized) @MainActor
struct FollowSheetImageTests {
    private nonisolated static let directory = ProcessInfo.processInfo.environment["NISAB_FOLLOW_SHEET_DIR"]

    struct Sample: Sendable, CustomStringConvertible {
        let description: String
        var settings = AlertSettings.defaults
        var status = UNAuthorizationStatus.authorized
        var refreshes = true
        var size = DynamicTypeSize.large
    }

    private nonisolated static let samples = [
        Sample(description: "1-normal"),
        Sample(description: "2-quiet-hours", settings: AlertSettings(quietHoursEnabled: true, quietTimeZone: "GMT")),
        Sample(description: "3-notifications-off", status: .denied),
        Sample(description: "4-notifications-not-asked", status: .notDetermined),
        Sample(description: "5-alerts-off", settings: AlertSettings(
            weeklyDeficitEnabled: false, runsOutEnabled: false, sessionThresholds: [], sessionResetEnabled: false
        )),
        Sample(description: "6-background-refresh-off", refreshes: false),
        Sample(description: "7-one-provider-off", settings: AlertSettings(disabledProviders: ["codex"])),
        Sample(description: "8-two-providers-off-quiet", settings: AlertSettings(disabledProviders: ["claude", "codex"], quietHoursEnabled: true, quietTimeZone: "GMT")),
        Sample(description: "9-largest-text", settings: AlertSettings(quietHoursEnabled: true, quietTimeZone: "GMT"), refreshes: false, size: .accessibility5),
    ]

    @Test(.enabled(if: directory != nil), arguments: samples)
    func writesSamplesWhenAsked(_ sample: Sample) async throws {
        let directory = URL(fileURLWithPath: try #require(Self.directory), isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let rig = try FollowRig()
        try rig.publish(["claude": 62, "codex": 35, "cursor": 18, "gemini": 44])
        var settings = sample.settings
        settings.updatedAt = rig.now
        rig.alertStore.settingsRecordToReturn = CloudRecords.record(settings)
        let permission = NotificationPermission(client: FakeNotificationCenter(status: sample.status)) { true }
        await permission.refresh()
        let mode = rig.mode(permission: permission)
        await rig.repository.refresh()
        await mode.live.alerts.refresh()
        let sheet = FollowSheet(follow: rig.follow, providers: ["claude", "codex", "cursor", "gemini"]) { sample.refreshes }
            .dynamicTypeSize(sample.size)
            .environment(mode)
            .environment(mode.router)
            .environment(permission)
            .displayEnvironment()
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: Color(uiColor: .systemBackground).sheet(isPresented: .constant(true)) { sheet })
        window.makeKeyAndVisible()
        defer {
            window.isHidden = true
            window.windowScene = nil
        }
        for style in [UIUserInterfaceStyle.light, .dark] {
            window.overrideUserInterfaceStyle = style
            try await Task.sleep(for: .seconds(1))
            let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }
            let language = DisplayLocale.current.language.languageCode?.identifier ?? "en"
            let name = "\(language)-\(sample.description)-\(style == .dark ? "dark" : "light").png"
            try #require(image.pngData()).write(to: directory.appending(path: name))
        }
    }
}
