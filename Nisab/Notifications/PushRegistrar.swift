import NisabCore
import os

@MainActor
final class PushRegistrar {
    private static let logger = Logger(subsystem: "com.SamuraiStudios.Nisab", category: "push")

    private(set) var subscriptionSaved = false

    private let store: any AlertStore
    private let registerForRemoteNotifications: @MainActor () -> Void
    private let unregisterForRemoteNotifications: @MainActor () -> Void
    private var save: Task<Bool, Never>?

    init(
        store: any AlertStore, registerForRemoteNotifications: @escaping @MainActor () -> Void,
        unregisterForRemoteNotifications: @escaping @MainActor () -> Void
    ) {
        self.store = store
        self.registerForRemoteNotifications = registerForRemoteNotifications
        self.unregisterForRemoteNotifications = unregisterForRemoteNotifications
    }

    @discardableResult
    func register() async -> Bool {
        registerForRemoteNotifications()
        if subscriptionSaved { return true }
        let task = save ?? Task { await saveSubscription() }
        save = task
        return await task.value
    }

    func unregister() {
        unregisterForRemoteNotifications()
    }

    private func saveSubscription() async -> Bool {
        defer { save = nil }
        do {
            try await store.saveSubscription(AlertSubscription.make())
            subscriptionSaved = true
            return true
        } catch {
            Self.logger.error("Could not save the alert subscription: \(error.localizedDescription, privacy: .public)")
            return await hasEarlierSubscription()
        }
    }

    private func hasEarlierSubscription() async -> Bool {
        do {
            return try await store.hasSubscription(AlertSubscription.id)
        } catch {
            Self.logger.error("Could not look up the alert subscription: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }
}
