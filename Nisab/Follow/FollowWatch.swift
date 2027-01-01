import Foundation
import os

@MainActor
final class FollowWatch {
    private static let logger = Logger(subsystem: "com.SamuraiStudios.Nisab", category: "follow")

    private(set) var id: String?
    private var task: Task<Void, Never>?

    func watch(_ live: RunningFollow?, client: any ActivityClient, now: @escaping () -> Date, onEnd: @escaping @MainActor (String) async -> Bool?) {
        guard live?.id != id else { return }
        task?.cancel()
        id = live?.id
        task = live.map { live in
            Task {
                guard let end = await client.end(of: live.id), !Task.isCancelled else { return }
                let age = now().timeIntervalSince(live.startedAt)
                guard let canRenew = await Task(operation: { await onEnd(live.id) }).value else { return }
                Self.logger.notice("\(FollowListing.line(end, age: age, canRenew: canRenew), privacy: .public)")
            }
        }
    }
}
