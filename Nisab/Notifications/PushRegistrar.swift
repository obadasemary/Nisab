import NisabCore
import os

@MainActor
final class PushRegistrar {
    private static let logger = Logger(subsystem: "com.SamuraiStudios.Nisab", category: "push")

    private(set) var subscriptionSaved = false

    private let store: any AlertStore
    private let account: @MainActor () async throws -> String
    private let registerForRemoteNotifications: @MainActor () -> Void
    private let unregisterForRemoteNotifications: @MainActor () -> Void
    private(set) var save: Task<Bool, Never>?
    private var savedAccount: String?
    private var changes = 0
    private var isPaused = false
    private var isHeld = false

    init(
        store: any AlertStore, account: @escaping @MainActor () async throws -> String,
        registerForRemoteNotifications: @escaping @MainActor () -> Void,
        unregisterForRemoteNotifications: @escaping @MainActor () -> Void
    ) {
        self.store = store
        self.account = account
        self.registerForRemoteNotifications = registerForRemoteNotifications
        self.unregisterForRemoteNotifications = unregisterForRemoteNotifications
    }

    @discardableResult
    func register() async -> Bool {
        registerForRemoteNotifications()
        let task = save ?? Task { await saveSubscription() }
        save = task
        return await task.value
    }

    func unregister() {
        isHeld = false
        unregisterForRemoteNotifications()
    }

    func accountChanged() {
        changes += 1
        subscriptionSaved = false
    }

    func pause() {
        isPaused = true
    }

    func resume() -> Bool {
        isPaused = false
        defer { isHeld = false }
        return isHeld
    }

    private func saveSubscription() async -> Bool {
        defer { save = nil }
        while true {
            let change = changes
            let owner = try? await account()
            guard change == changes else { continue }
            if let owner, owner == savedAccount { subscriptionSaved = true }
            if subscriptionSaved, owner == nil || owner == savedAccount { return true }
            guard !isPaused else {
                isHeld = true
                return true
            }
            let delivers = await save(for: owner)
            if change == changes, let delivers { return delivers }
        }
    }

    private func save(for owner: String?) async -> Bool? {
        subscriptionSaved = false
        let change = changes
        do {
            try await store.saveSubscription(AlertSubscription.make())
        } catch {
            Self.logger.error("Could not save the alert subscription: \(error.localizedDescription, privacy: .public)")
            return await hasEarlierSubscription()
        }
        let current = try? await account()
        if let owner, let current, owner != current { return nil }
        if let owner, owner == current { savedAccount = owner }
        subscriptionSaved = change == changes
        return true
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
