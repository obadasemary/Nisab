import CryptoKit
import Foundation
import Observation

/// Remembers, for each iCloud account, a deletion that has not finished or that no Mac has published after.
@Observable @MainActor
final class DeletionLog {
    enum Mark: String, Codable { case started, finished }

    private struct Entry: Codable {
        var mark: Mark
        var names: Set<String> = []
        var id = UUID()
    }

    static let key = "cloudDataDeletions"

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let account: @Sendable () async throws -> String
    @ObservationIgnored private var entries: [String: Entry] {
        didSet { save() }
    }

    init(defaults: UserDefaults, account: @escaping @Sendable () async throws -> String) {
        self.defaults = defaults
        self.account = account
        entries = defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode([String: Entry].self, from: $0) } ?? [:]
    }

    var isEmpty: Bool { entries.isEmpty }

    /// Asks iCloud every time, because the account can change while the app is open.
    func currentAccount() async throws -> String {
        try await account()
    }

    func mark(for account: String) -> Mark? {
        entries[Self.id(account)]?.mark
    }

    func names(for account: String) -> Set<String> {
        entries[Self.id(account)]?.names ?? []
    }

    func start(_ account: String, names: [String]) {
        entries[Self.id(account)] = Entry(mark: .started, names: self.names(for: account).union(names))
    }

    func add(_ names: [String], for account: String) {
        guard mark(for: account) == .started else { return }
        entries[Self.id(account)]?.names.formUnion(names)
    }

    func finish(_ account: String) {
        entries[Self.id(account)] = Entry(mark: .finished)
    }

    /// True when this account has no deletion that a Mac still has to follow. An unknown account has to wait.
    func allowsUploads(macPublished: () async -> Bool = { false }) async -> Bool {
        guard !isEmpty else { return true }
        guard let account = try? await account() else { return false }
        switch mark(for: account) {
        case .none: return true
        case .started: return false
        case .finished:
            let finished = entries[Self.id(account)]?.id
            guard await macPublished(), (try? await self.account()) == account, entries[Self.id(account)]?.id == finished else { return false }
            entries[Self.id(account)] = nil
            return true
        }
    }

    private func save() {
        guard !entries.isEmpty, let data = try? JSONEncoder().encode(entries) else {
            defaults.removeObject(forKey: Self.key)
            return
        }
        defaults.set(data, forKey: Self.key)
    }

    private static func id(_ account: String) -> String {
        SHA256.hash(data: Data(account.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}
