import Foundation
import NisabCore

@MainActor
final class FollowStore {
    private enum Key {
        static let lastChoice = "follow.lastChoice"
        static let account = "follow.account"
        static let settings = "follow.settings"
        static let timedOut = "follow.timedOut"
    }

    private let defaults: UserDefaults?
    private var memory: [String: Data] = [:]

    init(defaults: UserDefaults?) {
        self.defaults = defaults
    }

    var followed: FollowChoice? { choice(FollowStorage.choiceKey) }
    var lastChoice: FollowChoice? { choice(Key.lastChoice) }
    var account: String? { data(Key.account).flatMap { String(bytes: $0, encoding: .utf8) } }

    var hasTimedOut: Bool {
        get { data(Key.timedOut) != nil }
        set { set(newValue ? Data() : nil, for: Key.timedOut) }
    }

    var settings: FollowSettings {
        get { data(Key.settings).flatMap { try? JSONDecoder().decode(FollowSettings.self, from: $0) } ?? FollowSettings() }
        set { set(try? JSONEncoder().encode(newValue), for: Key.settings) }
    }

    func follow(_ choice: FollowChoice, account: String) {
        let data = try? JSONEncoder().encode(choice)
        set(data, for: Key.lastChoice)
        set(Data(account.utf8), for: Key.account)
        set(data, for: FollowStorage.choiceKey)
        hasTimedOut = false
    }

    func stop(keepsAccount: Bool = false) {
        set(nil, for: FollowStorage.choiceKey)
        hasTimedOut = false
        if !keepsAccount { set(nil, for: Key.account) }
    }

    func forget() {
        stop()
        set(nil, for: Key.lastChoice)
    }

    private func choice(_ key: String) -> FollowChoice? {
        data(key).flatMap { try? JSONDecoder().decode(FollowChoice.self, from: $0) }
    }

    private func data(_ key: String) -> Data? {
        defaults.map { $0.data(forKey: key) } ?? memory[key]
    }

    private func set(_ data: Data?, for key: String) {
        guard let defaults else {
            memory[key] = data
            return
        }
        if let data {
            defaults.set(data, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }
}
