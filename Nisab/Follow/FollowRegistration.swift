import Foundation

@MainActor
final class FollowRegistration {
    private static let key = "follow.registered"

    private(set) var saving: Task<Void, Never>?

    private let registrar: PushRegistrar
    private let permission: NotificationPermission
    private let defaults: UserDefaults
    private var isFollowing = false
    private var saves = 0

    init(registrar: PushRegistrar, permission: NotificationPermission, defaults: UserDefaults) {
        self.registrar = registrar
        self.permission = permission
        self.defaults = defaults
    }

    func connect(to follow: FollowController) {
        follow.onFollowing = { [self] in await followingChanged(to: $0) }
    }

    private func followingChanged(to isFollowing: Bool) async {
        let wasFollowing = self.isFollowing
        self.isFollowing = isFollowing
        if isFollowing {
            register(again: wasFollowing)
        } else if defaults.bool(forKey: Self.key) {
            await unregister()
        }
    }

    private func register(again: Bool) {
        guard !again || (!registrar.subscriptionSaved && saves == 0) else { return }
        defaults.set(true, forKey: Self.key)
        saves += 1
        saving = Task {
            if isFollowing { await registrar.register() }
            saves -= 1
        }
    }

    private func unregister() async {
        let isGranted = await permission.isGrantedNow()
        guard !isFollowing else { return }
        if !isGranted { registrar.unregister() }
        defaults.removeObject(forKey: Self.key)
    }
}
