import NisabCore
import os
import UIKit
import UserNotifications

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    private static let logger = Logger(subsystem: "com.SamuraiStudios.Nisab", category: "push")

    @MainActor static var onLaunch: (@MainActor (AppDelegate) -> Void)?

    @MainActor var onOpenProvider: ((String) -> Void)? {
        didSet { deliverPendingProvider() }
    }

    @MainActor var onAlertPush: (@MainActor (AlertPush) async -> Void)? {
        didSet { deliverPendingPushes() }
    }

    @MainActor var onAlertReceived: (@MainActor () async -> Void)?

    @MainActor var follow: FollowController?

    static func activityLine(_ result: FollowController.AlertResult, firedAt: Date?, sentAt: Date?, now: Date) -> String {
        let end = result == .updated ? sentAt ?? now : now
        let seconds = firedAt.map { String(format: "%.0f s", end.timeIntervalSince($0)) } ?? "unknown time"
        return "activity \(result.rawValue), \(seconds) after the alert"
    }

    @MainActor var readingDate: (@MainActor () -> Date?)?

    @MainActor var onRemoteRegistration: ((_ succeeded: Bool) -> Void)?

    @MainActor var isOpen: () -> Bool = { true }

    @MainActor lazy var settingsDefaults = UserDefaults(suiteName: NisabApp.appGroup) ?? .standard
    @MainActor lazy var scheduler = ResetFallbackScheduler(center: SystemFallbackCenter(), defaults: settingsDefaults)
    @MainActor var refreshDeadline: Duration = .seconds(25)

    @MainActor private var pendingProvider: String?
    @MainActor private var pendingPushes: [AlertPush] = []

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        Self.onLaunch?(self)
        let isConnected = onAlertReceived != nil
        Self.logger.notice("launch: connected: \(isConnected, privacy: .public)")
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        onRemoteRegistration?(true)
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: any Error) {
        Self.logger.error("Could not register for remote notifications: \(error.localizedDescription, privacy: .public)")
        onRemoteRegistration?(false)
    }

    nonisolated func application(
        _ application: UIApplication,
        didReceiveRemoteNotification userInfo: [AnyHashable: Any],
        fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void
    ) {
        let push = AlertNotification.push(from: userInfo)
        nonisolated(unsafe) let completion = completionHandler
        Task { @MainActor in
            completion(await self.receiveRemoteNotification(push))
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        let push = AlertNotification.push(from: notification.request.content.userInfo)
        nonisolated(unsafe) let userInfo = notification.request.content.userInfo
        nonisolated(unsafe) let completion = completionHandler
        Task { @MainActor in
            let options = self.presentationOptions(for: userInfo, now: .now)
            await self.present(push)
            completion(options)
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let userInfo = response.notification.request.content.userInfo
        let push = AlertNotification.push(from: userInfo)
        let provider = AlertNotification.provider(from: userInfo)
        nonisolated(unsafe) let completion = completionHandler
        Task { @MainActor in
            await self.respond(to: push, provider: provider)
            completion()
        }
    }

    @MainActor func presentationOptions(for userInfo: [AnyHashable: Any], now: Date) -> UNNotificationPresentationOptions {
        let announced = AnnouncedReturns.load(from: settingsDefaults)
        return RepeatedReset.matches(userInfo, announced: announced, now: now) ? [.list] : [.banner, .list, .sound]
    }

    @MainActor func open(_ provider: String) {
        if let onOpenProvider {
            onOpenProvider(provider)
        } else {
            pendingProvider = provider
        }
    }

    @MainActor @discardableResult func receive(_ push: AlertPush) async -> Bool {
        guard isOpen() else {
            pendingPushes.append(push)
            return false
        }
        if let onAlertPush {
            await onAlertPush(push)
            return true
        }
        pendingPushes.append(push)
        switch push.kind {
        case .sessionReset:
            await scheduler.handle(push, settings: .defaults, primaryLabel: nil)
            return true
        case .sessionThreshold:
            guard let settings = AlertSettingsMirror.read(from: settingsDefaults) else { return false }
            await scheduler.handle(push, settings: settings, primaryLabel: nil)
            return true
        default:
            return false
        }
    }

    @MainActor func present(_ push: AlertPush?) async {
        if let push { await receive(push) }
        if let onAlertReceived {
            Task { await onAlertReceived() }
        }
    }

    @MainActor func respond(to push: AlertPush?, provider: String?) async {
        if let provider { open(provider) }
        if let push { await receive(push) }
    }

    @MainActor private func receiveRemoteNotification(_ push: AlertPush?) async -> UIBackgroundFetchResult {
        guard isOpen() || push != nil else { return .noData }
        if let push, await !receive(push) { return .noData }
        guard let onAlertReceived else { return push == nil ? .noData : .newData }
        let start = ContinuousClock.now
        let state = UIApplication.shared.applicationState
        let previous = readingDate?() ?? .distantPast
        let progress = follow?.progress
        await Self.run(onAlertReceived, deadline: refreshDeadline)
        let isNewer = (readingDate?() ?? .distantPast) > previous
        Self.logHandled(push, in: state, took: start.duration(to: .now), isNewer: isNewer)
        if push != nil, let follow, let progress {
            let line = Self.activityLine(follow.alertResult(since: progress), firedAt: push?.firedAt, sentAt: follow.progress.sentAt, now: .now)
            Self.logger.notice("\(line, privacy: .public)")
        }
        return .newData
    }

    private static func logHandled(_ push: AlertPush?, in state: UIApplication.State, took: Duration, isNewer: Bool) {
        let seconds = String(format: "%.1f", took / .seconds(1))
        let age = push?.firedAt.map { String(format: "%.0f s", Date.now.timeIntervalSince($0)) } ?? "unknown"
        logger.notice(
            """
            alert handled: app \(name(of: state), privacy: .public), took \(seconds, privacy: .public) s, \
            alert age: \(age, privacy: .public), newer reading meanwhile: \(isNewer, privacy: .public)
            """
        )
    }

    private static func name(of state: UIApplication.State) -> String {
        switch state {
        case .active: "active"
        case .inactive: "inactive"
        case .background: "background"
        @unknown default: "unknown"
        }
    }

    @MainActor private static func run(_ work: @escaping @MainActor () async -> Void, deadline: Duration) async {
        let (finished, continuation) = AsyncStream.makeStream(of: Void.self)
        let timer = Task {
            try? await Task.sleep(for: deadline)
            continuation.yield()
        }
        Task { @MainActor in
            await work()
            continuation.yield()
        }
        for await _ in finished { break }
        timer.cancel()
        continuation.finish()
    }

    @MainActor private func deliverPendingPushes() {
        guard let onAlertPush, !pendingPushes.isEmpty else { return }
        let pushes = pendingPushes
        pendingPushes = []
        Task { @MainActor in
            for push in pushes {
                await onAlertPush(push)
            }
        }
    }

    @MainActor private func deliverPendingProvider() {
        guard let provider = pendingProvider, let onOpenProvider else { return }
        pendingProvider = nil
        onOpenProvider(provider)
    }
}
