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

    enum AlertResult: String { case updated, unchanged, failed, noActivity = "none" }

    func alertResult(since earlier: Progress) -> AlertResult {
        guard isFollowed else { return .noActivity }
        if progress.sends != earlier.sends { return .updated }
        return progress.answers == earlier.answers ? .failed : .unchanged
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
        return FollowState(rows: rows + missing, preparedAt: preparedAt, oldReadingShows: oldReadingShows)
    }
}
