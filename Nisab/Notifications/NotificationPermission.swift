import Observation
import os
import UserNotifications

protocol NotificationCenterClient: Sendable {
    func authorizationStatus() async -> UNAuthorizationStatus
    func requestAuthorization() async throws -> Bool
}

struct SystemNotificationCenter: NotificationCenterClient {
    func authorizationStatus() async -> UNAuthorizationStatus {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    func requestAuthorization() async throws -> Bool {
        try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }
}

@Observable @MainActor
final class NotificationPermission {
    private static let logger = Logger(subsystem: "com.SamuraiStudios.Nisab", category: "push")

    enum State: Equatable {
        case unknown
        case notDetermined
        case granted
        case denied

        var mayNotify: Bool { self == .granted || self == .unknown }
    }

    private(set) var state: State = .unknown
    private var subscriptionFailed = false
    var remoteRegistrationFailed = false

    var deliveryFailed: Bool {
        state == .granted && (subscriptionFailed || remoteRegistrationFailed)
    }

    @ObservationIgnored private let client: (any NotificationCenterClient)?
    @ObservationIgnored private let onGranted: @MainActor () async -> Bool

    init(client: any NotificationCenterClient, onGranted: @escaping @MainActor () async -> Bool) {
        self.client = client
        self.onGranted = onGranted
    }

    init() {
        client = nil
        onGranted = { true }
    }

    func refresh() async {
        guard let client else { return }
        state = Self.state(for: await client.authorizationStatus())
        if state == .granted {
            subscriptionFailed = await !onGranted()
        }
    }

    func isGrantedNow() async -> Bool {
        guard let client else { return true }
        return Self.state(for: await client.authorizationStatus()) == .granted
    }

    func activate(setupCompleted: Bool) async {
        if setupCompleted {
            await requestIfNeeded()
        } else {
            await refresh()
        }
    }

    func requestIfNeeded() async {
        await refresh()
        guard let client, state == .notDetermined else { return }
        do {
            _ = try await client.requestAuthorization()
        } catch {
            Self.logger.error("Notification permission request failed: \(error.localizedDescription, privacy: .public)")
        }
        await refresh()
    }

    private static func state(for status: UNAuthorizationStatus) -> State {
        switch status {
        case .notDetermined: .notDetermined
        case .authorized, .provisional, .ephemeral: .granted
        case .denied: .denied
        @unknown default: .denied
        }
    }
}
