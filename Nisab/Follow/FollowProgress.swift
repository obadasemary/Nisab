import CryptoKit
import Foundation
import NisabCore

extension FollowController {
    enum Status: Equatable { case off, following, stoppedBySystem, notAllowed }
    enum StartResult: Equatable { case started, notAllowed, noReading, failed, cancelled }

    struct Progress: Equatable {
        var answers = 0
        var sends = 0
        var sentAt: Date?
    }

    enum KeptRows { case wait, drop, show }
    enum Publication { case sent, unchanged, waiting }
    enum AlertResult: String { case updated, unchanged, failed, noActivity = "none" }

    var isFollowed: Bool { status == .following || (status == .off && store.followed != nil) }

    var announcedChoice: FollowChoice? { status == .following ? store.followed : nil }

    var hasAccount: Bool { store.followed != nil || (store.account != nil && hasReturns()) }

    func alertResult(since earlier: Progress) -> AlertResult {
        guard isFollowed else { return .noActivity }
        if progress.sends != earlier.sends { return .updated }
        return progress.answers == earlier.answers ? .failed : .unchanged
    }

    func reportFollowing() async {
        guard status != .off || store.followed == nil else { return }
        await onFollowing?(status == .following)
    }

    func continueFollowing(with readings: () -> [String: FollowReading]) async -> Bool {
        let hasContinued = await renew(with: readings, isAskedFor: true)
        await reportFollowing()
        return hasContinued
    }

    @discardableResult
    func show(theme: String?) -> Task<Void, Never> {
        guard theme != self.theme else { return Task {} }
        self.theme = theme
        return Task { await showSettings() }
    }

    static func sample(client: any ActivityClient, now: @escaping () -> Date = Date.init) -> FollowController {
        FollowController(client: client, store: FollowStore(defaults: nil), isSample: true, now: now) { "" }
    }

    static func hash(_ account: String) -> String {
        SHA256.hash(data: Data(account.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

extension FollowState {
    func adding(_ held: [FollowRow]) -> FollowState {
        let missing = held.filter { row in !rows.contains { $0.provider == row.provider } }
        guard !missing.isEmpty else { return self }
        return FollowState(rows: rows + missing, preparedAt: preparedAt, oldReadingShows: oldReadingShows, look: look, theme: theme)
    }

    func rows(without kept: [FollowRow]) -> [FollowRow]? {
        let fresh = rows.filter { !kept.contains($0) }
        guard let newest = fresh.map(\.observedAt).max(), kept.allSatisfy({ $0.observedAt <= newest }) else { return nil }
        return fresh
    }
}
